import Foundation

/// How the page recovers by itself. A load that fails while online is tried again after a
/// short wait, a few times, before the notice is left for Try again (a load that fails offline
/// waits for the connection, which reloads it). A page that loads starts the count over. A page
/// whose process keeps ending reloads only a few times in a short spell, then waits for Try again.
public struct PageRecovery: Equatable, Sendable {
    /// The waits before each try again, in seconds.
    public static let retryDelays: [TimeInterval] = [5, 30, 120]

    /// At most this many reloads after a crash within `crashWindow` seconds.
    public static let crashReloads = 3
    public static let crashWindow: TimeInterval = 300

    public private(set) var failedLoads = 0
    /// When the page's process ended, within the last `crashWindow`, and was reloaded.
    public private(set) var recentCrashes: [Date] = []

    public init() {}

    /// A load failed: the wait before trying again, or nil to leave the notice.
    public mutating func loadFailed(online: Bool) -> TimeInterval? {
        guard online, failedLoads < Self.retryDelays.count else { return nil }
        defer { failedLoads += 1 }
        return Self.retryDelays[failedLoads]
    }

    public mutating func loaded() {
        failedLoads = 0
    }

    /// The page's process ended: whether to reload it by itself.
    public mutating func crashed(at now: Date) -> Bool {
        recentCrashes.removeAll { now.timeIntervalSince($0) >= Self.crashWindow }
        guard recentCrashes.count < Self.crashReloads else { return false }
        recentCrashes.append(now)
        return true
    }

    /// The hidden download page failed to load (`crashed` false) or iOS ended it: the wait before
    /// loading it again, or nil to wait for the connection or the app to change. Never the song's
    /// fault, so it costs the song no try.
    public mutating func downloadPageFailed(crashed: Bool, online: Bool, at now: Date) -> TimeInterval? {
        crashed ? (self.crashed(at: now) ? 0 : nil) : loadFailed(online: online)
    }

    /// Try again pressed, or the connection came back: both counts start over (a failed load
    /// tried again by itself keeps them).
    public mutating func triedAgain() {
        failedLoads = 0
        recentCrashes = []
    }
}
