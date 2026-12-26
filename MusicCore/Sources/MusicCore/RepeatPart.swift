import Foundation

/// A part of a song played over and over (the player's ⋯ → Repeat a part): marked at its start,
/// then at its end, until it is turned off or another song plays.
public struct RepeatPart: Equatable, Sendable {
    /// A part shorter than this is taken for a double tap.
    public static let shortest = 2.0

    public let videoId: String
    public let start: Double
    public private(set) var end: Double?

    public init(videoId: String, start: Double) {
        self.videoId = videoId
        self.start = max(start, 0)
    }

    /// Ends the part here, a second before the song's own end at the latest, so the song does not
    /// go on to the next one first. False when that leaves it too short.
    public mutating func finish(at place: Double, duration: Double) -> Bool {
        let last = duration > 0 ? min(place, duration - 1) : place
        guard last - start >= Self.shortest else { return false }
        end = last
        return true
    }

    /// Seconds until playback goes back to the start, 0 at the end or past it; nil before the end
    /// is marked.
    public func wait(from position: Double, speed: Double) -> Double? {
        end.map { max(($0 - position) / max(speed, 0.1), 0) }
    }
}
