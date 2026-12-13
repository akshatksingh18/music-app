import Foundation

/// After a call, Siri or an alarm, iOS may say playback should resume: only music that was
/// playing when the interruption began plays again, never a song Akshat had paused, and not
/// after he played or paused it himself meanwhile. An interruption iOS reports only because the
/// app was suspended changes nothing.
public struct InterruptionResume: Equatable, Sendable {
    /// Music was playing when the interruption began.
    public private(set) var wasPlaying = false

    /// iOS may pause the player just before it reports the interruption.
    public static let justStopped: TimeInterval = 2

    public init() {}

    /// Playing, or stopped within `justStopped` (the interruption's own pause).
    public static func wasPlaying(isPlaying: Bool, stoppedAt: Date?, now: Date) -> Bool {
        isPlaying || stoppedAt.map { now.timeIntervalSince($0) <= justStopped } ?? false
    }

    public mutating func began(wasPlaying: Bool, appWasSuspended: Bool) {
        guard !appWasSuspended else { return }
        self.wasPlaying = wasPlaying
    }

    /// Akshat played or paused himself: his choice stands.
    public mutating func userActed() {
        wasPlaying = false
    }

    /// The interruption ended: whether to play again. Answers once.
    public mutating func ended(shouldResume: Bool) -> Bool {
        defer { wasPlaying = false }
        return shouldResume && wasPlaying
    }
}
