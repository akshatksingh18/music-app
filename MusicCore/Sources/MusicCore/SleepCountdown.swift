import Foundation

/// The sleep timer's song-based endings: pause at the end of the song playing or after a number
/// of songs (the one playing counts as the first), or at the end of the phone list playing.
/// Checked about once a second with the song playing; if the exact end is missed, it pauses
/// right after the next song starts.
public struct SleepCountdown: Equatable, Sendable {
    public enum Goal: Equatable, Sendable {
        case songs(Int)
        case endOfList
    }

    public let goal: Goal
    /// Songs still to finish, the one playing included (for `.songs`).
    public private(set) var songsLeft: Int
    private var trackKey: String
    private var wasLast = false

    public init(_ goal: Goal, trackKey: String) {
        self.goal = goal
        self.trackKey = trackKey
        if case .songs(let count) = goal {
            songsLeft = max(count, 1)
        } else {
            songsLeft = 0
        }
    }

    /// Whether to pause now. `nearEnd`: the song playing is about to end; `isLastInList`: it is
    /// the last of the phone list, with nothing queued and Repeat all off.
    public mutating func due(trackKey: String, nearEnd: Bool, isLastInList: Bool) -> Bool {
        let changed = !trackKey.isEmpty && trackKey != self.trackKey
        if changed { self.trackKey = trackKey }
        switch goal {
        case .songs:
            if changed {
                songsLeft -= 1
                if songsLeft <= 0 { return true }
            }
            return songsLeft == 1 && nearEnd
        case .endOfList:
            if changed, wasLast { return true }
            wasLast = isLastInList
            return isLastInList && nearEnd
        }
    }
}
