import Foundation

/// Songs with a playback speed of their own (Only for this song in the player's Speed menu); the
/// rest play at the usual speed.
public struct SongSpeeds: Codable, Equatable, Sendable {
    struct Entry: Codable, Equatable, Sendable {
        var videoId: String
        var speed: Double
    }

    /// The most songs kept, the last set first.
    public static let limit = 300

    private(set) var entries: [Entry] = []

    public init() {}

    private enum CodingKeys: String, CodingKey { case entries }

    /// Read entry by entry: a damaged one drops alone.
    public init(from decoder: Decoder) throws {
        entries = try decoder.container(keyedBy: CodingKeys.self).lossyArray(of: Entry.self, forKey: .entries)
    }

    public var isEmpty: Bool { entries.isEmpty }

    /// The song's own speed, if it has one.
    public func speed(of videoId: String?) -> Double? {
        guard let videoId else { return nil }
        return entries.first { $0.videoId == videoId }?.speed
    }

    /// Gives a song its own speed (normal counts too, for a faster usual speed); nil forgets it.
    public mutating func set(_ speed: Double?, for videoId: String) {
        entries.removeAll { $0.videoId == videoId }
        guard let speed else { return }
        entries.insert(Entry(videoId: videoId, speed: speed), at: 0)
        if entries.count > Self.limit { entries.removeLast(entries.count - Self.limit) }
    }
}
