import Foundation

/// Downloaded songs whose file would not play, in a row. Each one goes on to the next song, but
/// a run of them (a whole list of broken files, or Repeat all over one) stops instead of skipping
/// on for ever. A song that plays a few seconds ends the run.
public struct FailedPlays: Equatable, Sendable {
    /// The failures in a row after which playback stops.
    public static let limit = 5
    /// Seconds a song must play to end the run.
    public static let playedEnough: Double = 5

    public private(set) var inARow = 0

    public init() {}

    /// A song would not play: whether to go on to the next. At the limit playback stops and
    /// the count starts again, so the next song picked is not stopped at its first failure.
    public mutating func failed() -> Bool {
        inARow += 1
        guard inARow < Self.limit else {
            inARow = 0
            return false
        }
        return true
    }

    /// A saved song is playing at `position`: past `playedEnough`, the run ends.
    public mutating func playing(at position: Double) {
        if position >= Self.playedEnough { inARow = 0 }
    }
}
