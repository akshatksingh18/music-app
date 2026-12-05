import Foundation

/// What the page reports about playback.
struct PlaybackState: Equatable {
    var title = ""
    var artist = ""
    var album = ""
    var artworkURL: URL?
    var position: Double = 0
    var duration: Double = 0
    var isPlaying = false
    var adShowing = false
    var pageURL = ""

    var trackKey: String { "\(title)\u{1}\(artist)" }

    init() {}

    /// Reads a `state` message from bridge.js; missing fields keep their defaults.
    init(message: [String: Any]) {
        title = message["title"] as? String ?? ""
        artist = message["artist"] as? String ?? ""
        album = message["album"] as? String ?? ""
        if let text = message["artwork"] as? String, let url = URL(string: text), url.scheme == "https" {
            artworkURL = url
        }
        position = (message["position"] as? NSNumber)?.doubleValue ?? 0
        duration = (message["duration"] as? NSNumber)?.doubleValue ?? 0
        isPlaying = (message["playing"] as? NSNumber)?.boolValue ?? false
        adShowing = (message["adShowing"] as? NSNumber)?.boolValue ?? false
        pageURL = message["url"] as? String ?? ""
    }
}

/// The phase 0 counters shown on the Tests panel. Kept on the phone between launches.
struct TestCounters: Codable, Equatable {
    var songsStarted = 0
    var adDataRemoved = 0
    var adsDetected = 0
    var adsSkippedByButton = 0
    var adsSeekedToEnd = 0
    var adsRanOut = 0
    var adSecondsMuted = 0.0
    var backgroundResumes = 0
    var resumeFailures = 0
    var unmuteFixes = 0
    var lockScreenCommands = 0
    var webKitLockScreenCommands = 0
    var pageReloads = 0
    var watchdogNudges = 0
    var pageUnresponsive = 0
    var restores = 0
    var keepAliveFailures = 0
    var longestBackgroundPlay = 0.0

    private static let key = "testCounters"

    static func load(from defaults: UserDefaults = .standard) -> TestCounters {
        guard let data = defaults.data(forKey: key),
              let counters = try? JSONDecoder().decode(TestCounters.self, from: data) else { return TestCounters() }
        return counters
    }

    func save(to defaults: UserDefaults = .standard) {
        if let data = try? JSONEncoder().encode(self) { defaults.set(data, forKey: Self.key) }
    }
}

/// Phase 0 switches for comparing against YouTube's and WebKit's own behaviour.
struct TestSettings: Codable, Equatable {
    var adRemoval = true
    var ownLockScreen = true
    var keepAlive = true

    private static let key = "testSettings"

    static func load(from defaults: UserDefaults = .standard) -> TestSettings {
        guard let data = defaults.data(forKey: key),
              let settings = try? JSONDecoder().decode(TestSettings.self, from: data) else { return TestSettings() }
        return settings
    }

    func save(to defaults: UserDefaults = .standard) {
        if let data = try? JSONEncoder().encode(self) { defaults.set(data, forKey: Self.key) }
    }
}

/// A short log of what happened, newest last, kept on the phone only.
struct EventLog {
    private(set) var lines: [String]
    private static let key = "eventLog"
    private static let limit = 200
    private static let clock: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "MMM d HH:mm:ss"
        return formatter
    }()

    static func load(from defaults: UserDefaults = .standard) -> EventLog {
        EventLog(lines: defaults.stringArray(forKey: key) ?? [])
    }

    mutating func add(_ text: String, at date: Date = Date(), to defaults: UserDefaults = .standard) {
        lines.append("\(Self.clock.string(from: date))  \(text)")
        if lines.count > Self.limit { lines.removeFirst(lines.count - Self.limit) }
        defaults.set(lines, forKey: Self.key)
    }

    mutating func clear(in defaults: UserDefaults = .standard) {
        lines = []
        defaults.removeObject(forKey: Self.key)
    }
}
