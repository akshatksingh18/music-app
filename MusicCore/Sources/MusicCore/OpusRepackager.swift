import Foundation

/// Opus audio taken out of a WebM file: its packets in play order, ready for an Apple container.
public struct OpusAudio: Equatable, Sendable {
    public var channels: Int
    /// Samples (at 48 kHz) the decoder drops from the start, from the OpusHead.
    public var preSkip: Int
    public var packets: [[UInt8]]
    /// Samples (at 48 kHz) in each packet.
    public var frames: [Int]

    public var totalFrames: Int { frames.reduce(0, +) }
    public var seconds: Double { Double(max(0, totalFrames - preSkip)) / 48_000 }
}

public enum OpusRepackError: Error, Equatable {
    case noOpusTrack
    case noPackets
    case badPacket
}

/// Repackages the page's WebM/Opus audio as CAF, which iOS plays (it cannot play WebM files).
/// The Opus packets are copied, not re-encoded, so the sound is unchanged.
public enum OpusRepackager {
    public static func caf(fromWebM data: Data) throws -> Data {
        try caf(extract(webM: data))
    }

    // MARK: WebM

    private enum ID {
        static let segment: UInt64 = 0x1853_8067
        static let info: UInt64 = 0x1549_A966
        static let timecodeScale: UInt64 = 0x2A_D7B1
        static let tracks: UInt64 = 0x1654_AE6B
        static let trackEntry: UInt64 = 0xAE
        static let trackNumber: UInt64 = 0xD7
        static let codecID: UInt64 = 0x86
        static let codecPrivate: UInt64 = 0x63A2
        static let audio: UInt64 = 0xE1
        static let channels: UInt64 = 0x9F
        static let cluster: UInt64 = 0x1F43_B675
        static let timecode: UInt64 = 0xE7
        static let blockGroup: UInt64 = 0xA0
        static let block: UInt64 = 0xA1
        static let simpleBlock: UInt64 = 0xA3
        /// Read through rather than skipped: their children are the elements above.
        static let containers: Set<UInt64> = [segment, info, tracks, audio, cluster, blockGroup]
    }

    private struct Track {
        var number: UInt64?
        var codec = ""
        var head: [UInt8] = []
        var channels: Int?
    }

    private struct Frame {
        var track: UInt64
        var time: Int64
        var lace: Int
        var packet: [UInt8]
    }

    /// Reads the Opus packets of a WebM file joined from the page's buffer pieces. Containers are
    /// read through in place, so a Segment or Cluster of unknown size is fine; an element cut off
    /// at the end (the last piece) is ignored. A cluster appended twice is kept once.
    public static func extract(webM data: Data) throws -> OpusAudio {
        let bytes = [UInt8](data)
        var reader = Reader(bytes: bytes)
        var tracks: [Track] = []
        var frames: [Frame] = []
        var scale: Int64 = 1_000_000
        var clusterTime: Int64 = 0

        while reader.offset < bytes.count {
            guard let id = reader.vint(keepMarker: true), let size = reader.vint(keepMarker: false) else { break }
            let unknown = size.value == (UInt64(1) << (7 * UInt64(size.length))) - 1
            if ID.containers.contains(id.value) { continue }
            if id.value == ID.trackEntry {
                tracks.append(Track())
                continue
            }
            let start = reader.offset
            guard !unknown, size.value <= UInt64(bytes.count - start) else { break }
            let end = start + Int(size.value)
            let payload = Array(bytes[start..<end])
            reader.offset = end
            switch id.value {
            case ID.timecodeScale: scale = Int64(clamping: unsigned(payload))
            case ID.trackNumber: if !tracks.isEmpty { tracks[tracks.count - 1].number = unsigned(payload) }
            case ID.codecID: if !tracks.isEmpty { tracks[tracks.count - 1].codec = String(decoding: payload, as: UTF8.self) }
            case ID.codecPrivate: if !tracks.isEmpty { tracks[tracks.count - 1].head = payload }
            case ID.channels: if !tracks.isEmpty { tracks[tracks.count - 1].channels = Int(clamping: unsigned(payload)) }
            case ID.timecode: clusterTime = Int64(clamping: unsigned(payload))
            case ID.simpleBlock, ID.block:
                if let block = try? blockFrames(payload) {
                    for (lace, packet) in block.packets.enumerated() {
                        frames.append(Frame(track: block.track, time: (clusterTime + Int64(block.relative)) * scale, lace: lace, packet: packet))
                    }
                }
            default:
                break
            }
        }

        let opus = tracks.filter { $0.codec == "A_OPUS" }
        guard let head = opus.last else { throw OpusRepackError.noOpusTrack }
        let numbers = Set(opus.compactMap(\.number))
        var seen = Set<[Int64]>()
        let ordered = frames
            .filter { numbers.isEmpty || numbers.contains($0.track) }
            .enumerated()
            .sorted { ($0.element.time, $0.element.lace, $0.offset) < ($1.element.time, $1.element.lace, $1.offset) }
            .map(\.element)
            .filter { seen.insert([$0.time, Int64($0.lace)]).inserted }
        guard !ordered.isEmpty else { throw OpusRepackError.noPackets }

        var audio = OpusAudio(channels: head.channels ?? 2, preSkip: 0, packets: [], frames: [])
        if head.head.count >= 12, head.head.starts(with: Array("OpusHead".utf8)) {
            audio.channels = Int(head.head[9])
            audio.preSkip = Int(head.head[10]) | Int(head.head[11]) << 8
        }
        // An empty or unreadable packet is left out rather than failing the song.
        for frame in ordered {
            guard let count = frameCount(ofPacket: frame.packet) else { continue }
            audio.packets.append(frame.packet)
            audio.frames.append(count)
        }
        guard !audio.packets.isEmpty else { throw OpusRepackError.noPackets }
        return audio
    }

    /// A Block or SimpleBlock body: track number, time relative to its cluster, and its frames
    /// (no lacing, or Xiph, fixed-size or EBML lacing).
    static func blockFrames(_ body: [UInt8]) throws -> (track: UInt64, relative: Int16, packets: [[UInt8]]) {
        var reader = Reader(bytes: body)
        guard let track = reader.vint(keepMarker: false), reader.offset + 3 <= body.count else { throw OpusRepackError.badPacket }
        let relative = Int16(bitPattern: UInt16(body[reader.offset]) << 8 | UInt16(body[reader.offset + 1]))
        let flags = body[reader.offset + 2]
        reader.offset += 3
        let lacing = (flags >> 1) & 3
        if lacing == 0 { return (track.value, relative, [Array(body[reader.offset...])]) }

        guard reader.offset < body.count else { throw OpusRepackError.badPacket }
        let count = Int(body[reader.offset]) + 1
        reader.offset += 1
        var sizes: [Int] = []
        switch lacing {
        case 1:
            for _ in 0..<(count - 1) {
                var size = 0
                while true {
                    guard reader.offset < body.count else { throw OpusRepackError.badPacket }
                    let byte = Int(body[reader.offset])
                    reader.offset += 1
                    size += byte
                    if byte != 255 { break }
                }
                sizes.append(size)
            }
        case 3:
            guard let first = reader.vint(keepMarker: false) else { throw OpusRepackError.badPacket }
            sizes.append(Int(clamping: first.value))
            for _ in 0..<max(0, count - 2) {
                guard let raw = reader.vint(keepMarker: false) else { throw OpusRepackError.badPacket }
                let bias = (Int64(1) << (7 * Int64(raw.length) - 1)) - 1
                sizes.append(sizes[sizes.count - 1] + Int(Int64(clamping: raw.value) - bias))
            }
        default:
            let rest = body.count - reader.offset
            guard rest % count == 0 else { throw OpusRepackError.badPacket }
            sizes = Array(repeating: rest / count, count: count - 1)
        }
        let used = sizes.reduce(0, +)
        guard sizes.allSatisfy({ $0 >= 0 }), reader.offset + used <= body.count else { throw OpusRepackError.badPacket }
        sizes.append(body.count - reader.offset - used)
        var packets: [[UInt8]] = []
        for size in sizes {
            packets.append(Array(body[reader.offset..<(reader.offset + size)]))
            reader.offset += size
        }
        return (track.value, relative, packets)
    }

    /// Samples (at 48 kHz) in one Opus packet, from its TOC byte (RFC 6716, section 3.1).
    public static func frameCount(ofPacket packet: [UInt8]) -> Int? {
        guard let toc = packet.first else { return nil }
        let config = Int(toc >> 3)
        let perFrame: Int
        switch config {
        case 0...11: perFrame = [480, 960, 1920, 2880][config & 3]
        case 12...15: perFrame = [480, 960][config & 1]
        default: perFrame = [120, 240, 480, 960][config & 3]
        }
        switch toc & 3 {
        case 0: return perFrame
        case 1, 2: return perFrame * 2
        default:
            guard packet.count > 1, packet[1] & 0x3F > 0 else { return nil }
            return perFrame * Int(packet[1] & 0x3F)
        }
    }

    private static func unsigned(_ bytes: [UInt8]) -> UInt64 {
        bytes.prefix(8).reduce(0) { $0 << 8 | UInt64($1) }
    }

    private struct Reader {
        let bytes: [UInt8]
        var offset = 0

        /// An EBML variable-length integer; IDs keep their length marker, sizes drop it.
        mutating func vint(keepMarker: Bool) -> (value: UInt64, length: Int)? {
            guard offset < bytes.count, bytes[offset] != 0 else { return nil }
            let first = bytes[offset]
            let length = first.leadingZeroBitCount + 1
            guard offset + length <= bytes.count else { return nil }
            var value = UInt64(keepMarker ? first : first & (0xFF >> length))
            for index in 1..<length { value = value << 8 | UInt64(bytes[offset + index]) }
            offset += length
            return (value, length)
        }
    }

    // MARK: CAF

    /// A CAF file of the packets: `desc` (Opus, 48 kHz), `pakt` (each packet's size, its sample
    /// count unless all are equal, and the pre-skip as priming) and `data`.
    public static func caf(_ audio: OpusAudio) -> Data {
        let constant = Set(audio.frames).count == 1 ? audio.frames[0] : 0
        var out = Bytes()
        out.ascii("caff")
        out.u16(1)
        out.u16(0)

        var desc = Bytes()
        desc.u64(Double(48_000).bitPattern)
        desc.ascii("opus")
        desc.u32(0) // format flags
        desc.u32(0) // bytes per packet: variable
        desc.u32(UInt32(constant))
        desc.u32(UInt32(audio.channels))
        desc.u32(0) // bits per channel
        out.chunk("desc", desc)

        var pakt = Bytes()
        pakt.u64(UInt64(audio.packets.count))
        pakt.u64(UInt64(max(0, audio.totalFrames - audio.preSkip)))
        pakt.u32(UInt32(audio.preSkip))
        pakt.u32(0) // remainder frames
        for (packet, frames) in zip(audio.packets, audio.frames) {
            pakt.varint(packet.count)
            if constant == 0 { pakt.varint(frames) }
        }
        out.chunk("pakt", pakt)

        var body = Bytes()
        body.u32(0) // edit count
        for packet in audio.packets { body.bytes += packet }
        out.chunk("data", body)
        return Data(out.bytes)
    }

    private struct Bytes {
        var bytes: [UInt8] = []
        mutating func ascii(_ text: String) { bytes += Array(text.utf8) }
        mutating func u16(_ value: UInt16) { bytes += [UInt8(value >> 8), UInt8(value & 0xFF)] }
        mutating func u32(_ value: UInt32) { for shift in stride(from: 24, through: 0, by: -8) { bytes.append(UInt8(truncatingIfNeeded: value >> UInt32(shift))) } }
        mutating func u64(_ value: UInt64) { for shift in stride(from: 56, through: 0, by: -8) { bytes.append(UInt8(truncatingIfNeeded: value >> UInt64(shift))) } }
        mutating func chunk(_ type: String, _ body: Bytes) {
            ascii(type)
            u64(UInt64(body.bytes.count))
            bytes += body.bytes
        }
        /// CAF's packet-table integer: big-endian groups of 7 bits, high bit set on all but the last.
        mutating func varint(_ value: Int) {
            var groups = [UInt8(value & 0x7F)]
            var rest = value >> 7
            while rest > 0 {
                groups.insert(UInt8(rest & 0x7F) | 0x80, at: 0)
                rest >>= 7
            }
            bytes += groups
        }
    }
}
