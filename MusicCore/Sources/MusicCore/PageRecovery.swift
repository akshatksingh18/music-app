import Foundation

/// How the page recovers by itself. A load that fails while online is tried again after a
/// short wait, a few times, before the notice is left for Try again (a load that fails offline
/// waits for the connection, which reloads it). A page that loads starts the count over.
public struct PageRecovery: Equatable, Sendable {
    /// The waits before each try again, in seconds.
    public static let retryDelays: [TimeInterval] = [5, 30, 120]

    public private(set) var failedLoads = 0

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
}
