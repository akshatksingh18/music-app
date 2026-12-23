import Foundation
import MusicCore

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
    /// The page's repeat mode: off, all or one.
    var repeatMode = "off"
    var loggedIn = false
    /// The address and the names belong to the same song (`SongChange`).
    var settled = true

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
        repeatMode = message["repeat"] as? String ?? "off"
        loggedIn = message["loggedIn"] as? Bool ?? false
    }

    /// The song's ID and list, read from the page address (watch?v=…&list=…).
    var videoId: String? { query("v") }
    var playlistId: String? { query("list") }

    /// The song playing, as a library item; nil during ads, before the page names it and while
    /// one song gives way to another.
    var item: MediaItem? {
        guard !adShowing, settled, !title.isEmpty, let videoId else { return nil }
        return MediaItem(
            kind: .song, title: title, subtitle: artist, artist: artist, album: album, thumbnail: artworkURL,
            videoId: videoId, duration: duration > 0 ? duration : nil)
    }

    private func query(_ name: String) -> String? {
        URLComponents(string: pageURL)?.queryItems?.first { $0.name == name }?.value
    }
}

/// Ads removed and ads that still started, today only; shown in the player and Settings.
struct DailyAdTally: Codable, Equatable {
    var day = ""
    var removed = 0
    var played = 0

    private static let key = "dailyAdTally"

    static func dayKey(_ date: Date) -> String {
        let parts = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return "\(parts.year ?? 0)-\(parts.month ?? 0)-\(parts.day ?? 0)"
    }

    mutating func add(removed: Int = 0, played: Int = 0, on date: Date) {
        let today = Self.dayKey(date)
        if today != day { self = DailyAdTally(day: today) }
        self.removed += removed
        self.played += played
    }

    func counts(on date: Date) -> (removed: Int, played: Int) {
        Self.dayKey(date) == day ? (removed, played) : (0, 0)
    }

    static func load(from defaults: UserDefaults = .standard) -> DailyAdTally {
        guard let data = defaults.data(forKey: key),
              let tally = try? JSONDecoder().decode(DailyAdTally.self, from: data) else { return DailyAdTally() }
        return tally
    }

    func save(to defaults: UserDefaults = .standard) {
        if let data = try? JSONEncoder().encode(self) { defaults.set(data, forKey: Self.key) }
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
    /// Also keeps songs played to the end in Downloads (off: only songs asked for are downloaded).
    var keepPlayedSongs = false
    /// Downloads also run on mobile data and personal hotspots (off: Wi-Fi only, as Spotify).
    var downloadOnMobileData = false
    /// Only downloaded songs play, even with a connection; downloading pauses.
    var offlineMode = false
    /// Music paused by headphones, Bluetooth or the car going away plays again when they come
    /// back within ten minutes.
    var resumeOnReconnect = true
    /// Tracks of 20 minutes or more (mixes, talks) carry on where they were left.
    var rememberLongPlaces = true
    /// Opening the app carries on with the last song by itself.
    var resumeOnOpen = false
    /// Music videos skip their intros and other non-music parts (SponsorBlock).
    var skipNonMusic = true
    /// Newer tested page scripts from Akshat's GitHub are fetched and used (`PageScripts`).
    var updatePageScripts = true
    /// Downloads fetch each song's whole audio file from the address the page asks for, in
    /// seconds (off: songs play through at up to 16×, as before).
    var wholeFileDownloads = true

    private static let key = "testSettings"

    init() {}

    // Settings saved by older versions lack newer switches; those start at their defaults.
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        adRemoval = try values.decodeIfPresent(Bool.self, forKey: .adRemoval) ?? true
        ownLockScreen = try values.decodeIfPresent(Bool.self, forKey: .ownLockScreen) ?? true
        keepAlive = try values.decodeIfPresent(Bool.self, forKey: .keepAlive) ?? true
        keepPlayedSongs = try values.decodeIfPresent(Bool.self, forKey: .keepPlayedSongs) ?? false
        downloadOnMobileData = try values.decodeIfPresent(Bool.self, forKey: .downloadOnMobileData) ?? false
        offlineMode = try values.decodeIfPresent(Bool.self, forKey: .offlineMode) ?? false
        resumeOnReconnect = try values.decodeIfPresent(Bool.self, forKey: .resumeOnReconnect) ?? true
        rememberLongPlaces = try values.decodeIfPresent(Bool.self, forKey: .rememberLongPlaces) ?? true
        resumeOnOpen = try values.decodeIfPresent(Bool.self, forKey: .resumeOnOpen) ?? false
        skipNonMusic = try values.decodeIfPresent(Bool.self, forKey: .skipNonMusic) ?? true
        updatePageScripts = try values.decodeIfPresent(Bool.self, forKey: .updatePageScripts) ?? true
        wholeFileDownloads = try values.decodeIfPresent(Bool.self, forKey: .wholeFileDownloads) ?? true
    }

    static func load(from defaults: UserDefaults = .standard) -> TestSettings {
        saved(in: defaults) ?? TestSettings()
    }

    /// Nil when none were saved, or the settings cannot be read yet (before the first unlock).
    static func saved(in defaults: UserDefaults = .standard) -> TestSettings? {
        defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(TestSettings.self, from: $0) }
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

extension ListProgress {
    private static let key = "listProgress"

    static func load(from defaults: UserDefaults = .standard) -> ListProgress {
        saved(in: defaults) ?? ListProgress()
    }

    static func saved(in defaults: UserDefaults = .standard) -> ListProgress? {
        defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(ListProgress.self, from: $0) }
    }

    func save(to defaults: UserDefaults = .standard) {
        if let data = try? JSONEncoder().encode(self) { defaults.set(data, forKey: Self.key) }
    }
}

extension LongPlaces {
    private static let key = "longPlaces"

    static func load(from defaults: UserDefaults = .standard) -> LongPlaces {
        saved(in: defaults) ?? LongPlaces()
    }

    static func saved(in defaults: UserDefaults = .standard) -> LongPlaces? {
        defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(LongPlaces.self, from: $0) }
    }

    func save(to defaults: UserDefaults = .standard) {
        if let data = try? JSONEncoder().encode(self) { defaults.set(data, forKey: Self.key) }
    }
}

/// Where the last song was, kept on the phone so Resume carries on from there after the app
/// restarts.
struct ResumePoint: Codable, Equatable {
    var item: MediaItem
    var playlistId: String?
    var position: Double
    var at: Date

    private static let key = "resumePoint"

    static func load(from defaults: UserDefaults = .standard) -> ResumePoint? {
        guard let data = defaults.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(ResumePoint.self, from: data)
    }

    func save(to defaults: UserDefaults = .standard) {
        if let data = try? JSONEncoder().encode(self) { defaults.set(data, forKey: Self.key) }
    }
}
