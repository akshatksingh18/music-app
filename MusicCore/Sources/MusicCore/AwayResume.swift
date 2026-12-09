import Foundation

/// Leaving the app for a moment (the app switcher, Control Center, another app) must not stop
/// the music: WebKit can pause the page as the app leaves the front, before the page hears that
/// it is away and undoes it. Coming back plays again when the page stopped around the time the
/// app left, unless Akshat paused it himself (`PlaybackIntent`).
public enum AwayResume {
    /// How long before leaving a stop still counts as caused by leaving (seconds).
    public static let window: TimeInterval = 3

    public static func shouldPlay(wantsPlayback: Bool, isPlaying: Bool, adShowing: Bool, hasSong: Bool,
                                  stoppedAt: Date?, awayAt: Date?) -> Bool {
        guard wantsPlayback, !isPlaying, !adShowing, hasSong, let stoppedAt, let awayAt else { return false }
        return stoppedAt >= awayAt.addingTimeInterval(-window)
    }
}
