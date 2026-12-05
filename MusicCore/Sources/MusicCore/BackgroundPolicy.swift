import Foundation

/// Whether Akshat wants music playing, from what he did rather than what the page shows.
/// Only explicit pauses (lock screen, AirPods, his own tap, headphones out, a call that does
/// not resume) turn it off; any time the page plays turns it on.
public struct PlaybackIntent: Equatable, Sendable {
    public private(set) var wantsPlayback = false
    public private(set) var lastPlayingAt: Date?

    public init() {}

    public mutating func observed(isPlaying: Bool, now: Date) {
        guard isPlaying else { return }
        wantsPlayback = true
        lastPlayingAt = now
    }

    public mutating func userPlayed(now: Date) {
        wantsPlayback = true
        lastPlayingAt = now
    }

    public mutating func userPaused() {
        wantsPlayback = false
    }
}

/// When the silent keep-alive loop runs: while music plays, and for a grace period after, so a
/// lock-screen play still finds the app running.
public enum KeepAlivePolicy {
    public static let grace: TimeInterval = 600

    public static func shouldRun(enabled: Bool, isPlaying: Bool, lastPlayingAt: Date?, now: Date) -> Bool {
        guard enabled else { return false }
        if isPlaying { return true }
        guard let lastPlayingAt else { return false }
        return now.timeIntervalSince(lastPlayingAt) < grace
    }
}

/// What the page last reported, as far as the watchdog cares.
public struct PlaybackSnapshot: Equatable, Sendable {
    public var isPlaying: Bool
    public var adShowing: Bool

    public init(isPlaying: Bool, adShowing: Bool) {
        self.isPlaying = isPlaying
        self.adShowing = adShowing
    }
}

public enum WatchdogAction: Equatable, Sendable {
    case none
    /// Ask the page for its state; it has said nothing for a while.
    case ping
    /// The page is paused although music is wanted: press play.
    case nudgePlay
    /// The page has not answered several pings: reload it at the last song.
    case reload
}

/// Runs every few seconds while the app is in the background and music is wanted.
public struct BackgroundWatchdog: Equatable, Sendable {
    public static let staleAfter: TimeInterval = 12
    public static let pausedFor: TimeInterval = 6
    public static let maxNudges = 3
    public static let maxUnanswered = 3

    public private(set) var unansweredPings = 0
    public private(set) var nudgesInARow = 0
    public private(set) var pausedSince: Date?

    public init() {}

    public mutating func decide(now: Date, lastStateAt: Date?, snapshot: PlaybackSnapshot?) -> WatchdogAction {
        guard let lastStateAt, let snapshot, now.timeIntervalSince(lastStateAt) <= Self.staleAfter else {
            if unansweredPings >= Self.maxUnanswered {
                unansweredPings = 0
                return .reload
            }
            unansweredPings += 1
            return .ping
        }
        if snapshot.isPlaying || snapshot.adShowing {
            pausedSince = nil
            return .none
        }
        let since = pausedSince ?? now
        pausedSince = since
        guard now.timeIntervalSince(since) >= Self.pausedFor, nudgesInARow < Self.maxNudges else { return .none }
        nudgesInARow += 1
        pausedSince = now
        return .nudgePlay
    }

    public mutating func stateReceived(_ snapshot: PlaybackSnapshot) {
        unansweredPings = 0
        if snapshot.isPlaying {
            nudgesInARow = 0
            pausedSince = nil
        }
    }

    public mutating func reset() {
        self = BackgroundWatchdog()
    }
}

/// The longest stretch of background playback without a stop, for the Tests panel. A gap up to
/// `allowedGap` (a song change, a short buffer) does not break the stretch.
public struct BackgroundRun: Equatable, Sendable {
    public static let allowedGap: TimeInterval = 15

    public private(set) var startedAt: Date?
    public private(set) var lastPlayingAt: Date?
    public private(set) var longest: TimeInterval

    public init(longest: TimeInterval = 0) {
        self.longest = longest
    }

    public mutating func update(inBackground: Bool, playing: Bool, now: Date) {
        if inBackground && playing {
            let start = startedAt ?? now
            startedAt = start
            lastPlayingAt = now
            longest = max(longest, now.timeIntervalSince(start))
        } else if inBackground, let last = lastPlayingAt, now.timeIntervalSince(last) <= Self.allowedGap {
            return
        } else {
            startedAt = nil
            lastPlayingAt = nil
        }
    }
}

/// Where to reopen the page after iOS ends it: the last YouTube Music song page and position.
public struct RestorePoint: Equatable, Sendable {
    public let url: URL
    public let position: Double

    public init?(pageURL: String, position: Double) {
        guard let url = URL(string: pageURL),
              url.scheme == "https",
              url.host == "music.youtube.com",
              url.path == "/watch",
              let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems,
              items.contains(where: { $0.name == "v" && !($0.value ?? "").isEmpty }) else { return nil }
        self.url = url
        self.position = position.isFinite ? max(0, position) : 0
    }
}

/// One second of 16-bit mono silence as a WAV file, looped by the keep-alive player.
public enum SilentAudio {
    public static func wav(seconds: Double = 1, sampleRate: Int = 22_050) -> Data {
        let samples = max(1, Int(Double(sampleRate) * seconds))
        let dataBytes = samples * 2
        var data = Data()
        func append(_ text: String) { data.append(contentsOf: Array(text.utf8)) }
        func append32(_ value: UInt32) { withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) } }
        func append16(_ value: UInt16) { withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) } }
        append("RIFF")
        append32(UInt32(36 + dataBytes))
        append("WAVE")
        append("fmt ")
        append32(16)
        append16(1)
        append16(1)
        append32(UInt32(sampleRate))
        append32(UInt32(sampleRate * 2))
        append16(2)
        append16(16)
        append("data")
        append32(UInt32(dataBytes))
        data.append(Data(count: dataBytes))
        return data
    }
}
