import Foundation

/// The container the page's audio arrives in, from its MIME type (`audio/mp4; codecs=…`).
public enum MediaContainer: String, Codable, Sendable {
    case mp4, webm, other

    public init(mime: String) {
        let base = mime.lowercased().split(separator: ";").first.map { $0.trimmingCharacters(in: .whitespaces) } ?? ""
        switch base {
        case "audio/mp4", "video/mp4": self = .mp4
        case "audio/webm", "video/webm": self = .webm
        default: self = .other
        }
    }

    public var fileExtension: String {
        switch self {
        case .mp4: "m4a"
        case .webm: "webm"
        case .other: "bin"
        }
    }
}

/// One song's audio as copied from the page's media buffer (the offline test): what arrived and
/// whether it is the whole song in order, so the joined file can be played without the page.
public struct OfflineTake: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var videoId: String
    public var take: Int
    public var title: String
    public var artist: String
    /// From the page as the take started; optional so takes saved without them still load.
    public var album: String?
    public var artworkURL: URL?
    public var mime: String
    public var container: MediaContainer
    public var startedAt: Date
    public var bytes = 0
    public var chunks = 0
    public var initSegments = 0
    public var missedChunks = 0
    public var seeks = 0
    public var duration: Double = 0
    public var lastPosition: Double = 0
    public var reachedEnd = false
    public var finished = false
    /// Filled in after the take ends: whether iOS can play the joined file, and its length.
    public var playable: Bool?
    public var fileDuration: Double?
    /// The file went to Downloads (a whole song that plays).
    public var keptInDownloads: Bool?

    /// Seeks this close to the start are the page's own (start, resume), not a jump.
    public static let startSeekLimit: Double = 3
    /// Takes numbered from here are whole files fetched at once (`wholefile.js`, which numbers
    /// them the same), not pieces copied as the page plays.
    public static let wholeFileBase = 1_000_000
    static let initBoxes: Set<String> = ["ftyp", "moov", "ebml"]

    public init(videoId: String, take: Int, mime: String, title: String = "", artist: String = "", startedAt: Date) {
        self.videoId = videoId
        self.take = take
        self.mime = mime
        self.container = MediaContainer(mime: mime)
        self.title = title
        self.artist = artist
        self.startedAt = startedAt
        self.id = "\(videoId)-\(take)-\(Int(startedAt.timeIntervalSince1970))"
    }

    public var fileName: String { "\(id).\(container.fileExtension)" }

    /// A whole file fetched at once rather than copied while the song played.
    public var isWholeFile: Bool { take >= Self.wholeFileBase }

    /// Whether a checked file of `length` seconds is this song: within 5 s of the page's length.
    /// A whole file needs that length known, since nothing else ties the file to the song.
    public func matchesSong(length: Double) -> Bool {
        if duration <= 0 { return !isWholeFile }
        return abs(length - duration) <= 5
    }

    /// The file played: WebM is repackaged as CAF, which iOS plays; others play as joined.
    public var playFileName: String { container == .webm ? "\(id).caf" : fileName }

    /// Records one buffer piece; the page numbers them per buffer, so a gap is a lost piece.
    public mutating func add(index: Int, box: String, size: Int) {
        if index > chunks { missedChunks += index - chunks }
        chunks = max(chunks, index) + 1
        bytes += size
        if Self.initBoxes.contains(box) { initSegments += 1 }
    }

    public mutating func noteSeek(at position: Double) {
        if position > Self.startSeekLimit { seeks += 1 }
    }

    public mutating func notePosition(_ position: Double, duration: Double) {
        if duration > 0 { self.duration = duration }
        lastPosition = max(lastPosition, position)
    }

    /// The song played to its end (or within 3 s of it).
    public var endReached: Bool { reachedEnd || (duration > 0 && lastPosition >= duration - 3) }

    /// Played from start to end in one go, with one header and no lost pieces.
    public var isWholeSong: Bool {
        endReached && initSegments == 1 && missedChunks == 0 && seeks == 0
    }

    /// One line for the Tests panel.
    public var verdict: String {
        if !finished { return "Saving…" }
        var problems: [String] = []
        if initSegments == 0 { problems.append("no header") }
        if initSegments > 1 { problems.append("\(initSegments) headers (quality changed)") }
        if missedChunks > 0 { problems.append("\(missedChunks) pieces lost") }
        if seeks > 0 { problems.append("jumped \(seeks)×") }
        if !endReached {
            problems.append("stopped at \(Int(lastPosition)) of \(Int(duration)) s")
        }
        return problems.isEmpty ? "Whole song" : problems.joined(separator: ", ")
    }

    /// Of takes copied as a song played, the IDs of all but each song's fullest one. The page
    /// starts a second buffer soon after the first, and a page reload can leave a piece behind;
    /// judged on their own, those would make a good download look broken.
    public static func superseded(_ takes: [OfflineTake]) -> Set<String> {
        let played = Dictionary(grouping: takes.filter { !$0.isWholeFile }, by: \.videoId)
        return Set(played.values.flatMap { group in
            group.sorted { ($0.bytes, $0.startedAt) > ($1.bytes, $1.startedAt) }.dropFirst().map(\.id)
        })
    }

    /// Keeps the newest `limit` takes; returns the ones to delete.
    public static func trim(_ takes: inout [OfflineTake], limit: Int) -> [OfflineTake] {
        takes.sort { $0.startedAt > $1.startedAt }
        guard takes.count > limit else { return [] }
        let removed = Array(takes[limit...])
        takes.removeLast(takes.count - limit)
        return removed
    }

    /// Files in a saving folder that no listed take owns (its pieces or their CAF copy): a
    /// song being saved when the app closed, or a take whose entry could not be read. Hidden
    /// files are left alone.
    public static func strayFiles(_ names: [String], takes: [OfflineTake], listRead: Bool = true) -> [String] {
        // A list not read (an early launch can read no settings) owns nothing it can vouch for.
        guard listRead else { return [] }
        let owned = Set(takes.flatMap { [$0.fileName, $0.playFileName] })
        return names.filter { !$0.hasPrefix(".") && !owned.contains($0) }
    }
}
