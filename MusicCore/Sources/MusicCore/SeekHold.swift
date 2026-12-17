import Foundation

/// After a seek, the place the player's bar shows (the lock screen's way): the new place, moving
/// on as the song plays, until the player reports a place near it, for up to `window` seconds.
/// Without it the bar went back to the old place until the next report.
public struct SeekHold: Equatable, Sendable {
    public static let window: TimeInterval = 6
    /// A reported place this close to where the seek should be by now counts as landed.
    public static let tolerance: Double = 2.5

    public var videoId: String?
    public var target: Double
    public var at: Date

    public init(videoId: String?, target: Double, at: Date) {
        self.videoId = videoId
        self.target = target
        self.at = at
    }

    /// The place to show at `date`: `reported` (the player's own, moved on since its last report)
    /// once it is near the seek, after the window or on another song; else the seek's place.
    public func position(reported: Double, videoId current: String?, playing: Bool, speed: Double, at date: Date) -> Double {
        let since = date.timeIntervalSince(at)
        guard current == videoId, since >= 0, since < Self.window else { return reported }
        let expected = target + (playing ? since * speed : 0)
        return abs(reported - expected) > Self.tolerance ? expected : reported
    }
}
