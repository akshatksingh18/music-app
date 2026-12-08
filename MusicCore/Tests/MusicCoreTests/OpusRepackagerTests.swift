import XCTest
@testable import MusicCore

final class OpusRepackagerTests: XCTestCase {
    private let silence: [UInt8] = [0xF8, 0xFF, 0xFE]

    /// Synthetic two seconds of Opus silence shaped like the page's buffer (scripts/make-opus-fixture.py).
    private func fixture() throws -> Data {
        let url = try XCTUnwrap(Bundle.module.url(forResource: "opus-silence", withExtension: "webm", subdirectory: "Fixtures"))
        return try Data(contentsOf: url)
    }

    func testReadsEveryPacketOnceInOrder() throws {
        let audio = try OpusRepackager.extract(webM: fixture())
        XCTAssertEqual(audio.channels, 2)
        XCTAssertEqual(audio.preSkip, 312)
        XCTAssertEqual(audio.packets.count, 100, "the repeated cluster is kept once; laced and grouped blocks are read")
        XCTAssertTrue(audio.packets.allSatisfy { $0 == silence })
        XCTAssertEqual(Set(audio.frames), [960])
        XCTAssertEqual(audio.seconds, Double(96_000 - 312) / 48_000, accuracy: 0.0001)
    }

    func testCutOffLastPieceKeepsWhatArrived() throws {
        let data = try fixture()
        let audio = try OpusRepackager.extract(webM: data.prefix(data.count - 4))
        XCTAssertEqual(audio.packets.count, 100, "the cut copy of the repeated cluster adds nothing")
        let shorter = try OpusRepackager.extract(webM: data.prefix(700))
        XCTAssertGreaterThan(shorter.packets.count, 0)
        XCTAssertLessThan(shorter.packets.count, 100)
    }

    func testNotOpusIsRefused() {
        XCTAssertThrowsError(try OpusRepackager.extract(webM: Data([0x00, 0x01, 0x02]))) {
            XCTAssertEqual($0 as? OpusRepackError, .noOpusTrack)
        }
    }

    func testCAFLayout() throws {
        let caf = [UInt8](try OpusRepackager.caf(fromWebM: fixture()))
        XCTAssertEqual(Array(caf[0..<8]), Array("caff".utf8) + [0, 1, 0, 0])
        // desc: 32 bytes; 48 kHz, 'opus', variable bytes per packet, 960 frames per packet, stereo.
        XCTAssertEqual(Array(caf[8..<12]), Array("desc".utf8))
        XCTAssertEqual(be(caf, 12, 8), 32)
        XCTAssertEqual(Double(bitPattern: be(caf, 20, 8)), 48_000)
        XCTAssertEqual(Array(caf[28..<32]), Array("opus".utf8))
        XCTAssertEqual(be(caf, 36, 4), 0)
        XCTAssertEqual(be(caf, 40, 4), 960)
        XCTAssertEqual(be(caf, 44, 4), 2)
        // pakt: 100 packets, valid frames after the pre-skip, priming, then one size byte each.
        XCTAssertEqual(Array(caf[52..<56]), Array("pakt".utf8))
        XCTAssertEqual(be(caf, 56, 8), 24 + 100)
        XCTAssertEqual(be(caf, 64, 8), 100)
        XCTAssertEqual(be(caf, 72, 8), 96_000 - 312)
        XCTAssertEqual(be(caf, 80, 4), 312)
        XCTAssertEqual(be(caf, 84, 4), 0)
        XCTAssertEqual(Array(caf[88..<188]), Array(repeating: 3, count: 100))
        // data: edit count, then the packets.
        XCTAssertEqual(Array(caf[188..<192]), Array("data".utf8))
        XCTAssertEqual(be(caf, 192, 8), 4 + 300)
        XCTAssertEqual(caf.count, 200 + 4 + 300)
        XCTAssertEqual(Array(caf[204..<207]), silence)
    }

    func testUnequalPacketsListTheirSampleCounts() {
        let audio = OpusAudio(channels: 2, preSkip: 0, packets: [Array(repeating: 1, count: 200), [0x08]], frames: [960, 480])
        let caf = [UInt8](OpusRepackager.caf(audio))
        XCTAssertEqual(be(caf, 40, 4), 0, "frames per packet is 0 when packets differ")
        // Table after pakt's 24-byte header: 200 → 0x81 0x48, 960 → 0x87 0x40, 1 → 0x01, 480 → 0x83 0x60.
        XCTAssertEqual(Array(caf[88..<95]), [0x81, 0x48, 0x87, 0x40, 0x01, 0x83, 0x60])
    }

    func testFrameCountFromTOC() {
        XCTAssertEqual(OpusRepackager.frameCount(ofPacket: [0xF8]), 960)          // CELT 20 ms, one frame
        XCTAssertEqual(OpusRepackager.frameCount(ofPacket: [0xF9]), 1920)         // two frames
        XCTAssertEqual(OpusRepackager.frameCount(ofPacket: [0xFB, 0x03]), 2880)   // code 3: three frames
        XCTAssertEqual(OpusRepackager.frameCount(ofPacket: [0x18]), 2880)         // SILK 60 ms
        XCTAssertEqual(OpusRepackager.frameCount(ofPacket: [0x70]), 480)          // hybrid 10 ms
        XCTAssertEqual(OpusRepackager.frameCount(ofPacket: [0x80]), 120)          // CELT 2.5 ms
        XCTAssertNil(OpusRepackager.frameCount(ofPacket: []))
        XCTAssertNil(OpusRepackager.frameCount(ofPacket: [0xFB]))
    }

    func testEBMLAndFixedLacing() throws {
        // Track 1, time +5, EBML lacing, 3 frames: sizes 3, then +1 (4), and the rest (2).
        let ebml: [UInt8] = [0x81, 0x00, 0x05, 0x86, 0x02, 0x83, 0xC0] + [1, 1, 1] + [2, 2, 2, 2] + [3, 3]
        let laced = try OpusRepackager.blockFrames(ebml)
        XCTAssertEqual(laced.track, 1)
        XCTAssertEqual(laced.relative, 5)
        XCTAssertEqual(laced.packets, [[1, 1, 1], [2, 2, 2, 2], [3, 3]])
        // Fixed lacing, 2 frames of 2 bytes; a negative time.
        let fixed: [UInt8] = [0x81, 0xFF, 0xFE, 0x84, 0x01, 7, 7, 8, 8]
        let even = try OpusRepackager.blockFrames(fixed)
        XCTAssertEqual(even.relative, -2)
        XCTAssertEqual(even.packets, [[7, 7], [8, 8]])
        XCTAssertThrowsError(try OpusRepackager.blockFrames([0x81, 0x00, 0x00, 0x84, 0x01, 7, 7, 8]))
    }

    private func be(_ bytes: [UInt8], _ offset: Int, _ count: Int) -> UInt64 {
        bytes[offset..<(offset + count)].reduce(0) { $0 << 8 | UInt64($1) }
    }
}
