import Foundation

/// Only an explicit tool name gets a shortcut in music search. Never consume the query.
public enum ListeningShortcut: String, CaseIterable, Sendable {
    case downloads = "Downloads", bookmarks = "Bookmarks", stats = "Your stats", later = "Listen later"
    case lyrics = "Lyrics settings", backup = "Backup & restore", privacy = "Private session", offline = "Offline mode"

    public static func match(_ text: String) -> Self? {
        let query = text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        switch query {
        case "download", "saved downloads": return .downloads
        case "bookmark", "moments": return .bookmarks
        case "stats", "statistics": return .stats
        case "lyrics", "lrclib": return .lyrics
        case "backup", "back up", "restore": return .backup
        case "private": return .privacy
        case "offline": return .offline
        default: return allCases.first { $0.rawValue.lowercased() == query }
        }
    }
}

/// Search independent switches individually. Keep related actions (e.g. the storage
/// limit and the switch that enables it) together.
public enum SettingsControl: String, Sendable {
    case ads = "remove ads"
    case background = "keep playing when locked background"
    case headphones = "resume when headphones reconnect bluetooth car"
    case longMixes = "carry on long mixes where you left off resume"
    case skip = "skip non-music parts of videos intros talking SponsorBlock"
    case lockScreen = "app's own lock-screen controls"
    case openResume = "resume by itself when the app opens autoplay start last song"
    case bedtime = "bedtime sleep timer starts by itself night evening pause after minutes"
    case onRepeat = "keep on repeat downloaded smart downloads"
    case cellular = "download using mobile data cellular wi-fi wifi"
    case cache = "also keep songs played to the end cache limit for those"
    case files = "downloaded remove all downloads"
    case searches = "remember searches"
    case plays = "export listening CSV clear listening history"
}

/// Settings search stays local. Each result renders the same controls as its group.
public enum SettingsTopic: CaseIterable, Hashable, Sendable {
    case playback, lyrics, offline, storage, playlistLikes, home, library, privacy, history
    case backup, account, sync, scrobbling, alarm, diagnostics

    public func matches(_ text: String) -> Bool {
        guard !Self.words(text).isEmpty else { return false }
        if controls.isEmpty { return contains(text, in: keywords) }
        return controls.contains { includes($0, query: text) }
    }

    public func includes(_ control: SettingsControl, query: String) -> Bool {
        contains(query, in: keywords + " " + control.rawValue)
    }

    private var controls: [SettingsControl] {
        switch self {
        case .playback: [.ads, .background, .headphones, .longMixes, .openResume, .skip, .lockScreen, .bedtime]
        case .storage: [.onRepeat, .cellular, .cache, .files]
        case .history: [.searches, .plays]
        default: []
        }
    }

    private func contains(_ text: String, in index: String) -> Bool {
        let terms = Self.words(index)
        return Self.words(text).allSatisfy { word in terms.contains { $0.hasPrefix(word) } }
    }

    private static func words(_ text: String) -> [Substring] {
        text.lowercased().split { !$0.isLetter && !$0.isNumber }
    }

    private var keywords: String {
        switch self {
        case .playback:
            "playback"
        case .lyrics:
            "playback lyrics settings time-synced from LRCLIB karaoke"
        case .offline:
            "downloads storage offline mode airplane travel"
        case .storage:
            "downloads storage"
        case .playlistLikes:
            "home library like songs you add to playlists"
        case .home:
            "home order of sections reorder show all " + HomeSection.allCases.map(\.title).joined(separator: " ")
        case .library:
            "library shortcuts show all " + LibraryShortcut.allCases.map(\.title).joined(separator: " ")
        case .privacy:
            "privacy private session six hours"
        case .history:
            "privacy history"
        case .backup:
            "backup back up now restore from a backup to files last backup automatic folder choose change for daily copies iCloud drive last copy turn off"
        case .account:
            "account YouTube Music show the page sign in on signed out login"
        case .sync:
            "account sync likes and playlists with the account YouTube Music waiting to send in step apply keep sync now start over"
        case .scrobbling:
            "account scrobbling ListenBrainz user token connect disconnect waiting to send listens now"
        case .alarm:
            "wake-up alarm wakeup time repeat playlist shuffle schedule days set cancel"
        case .diagnostics:
            "about diagnostics ads removed today that still started tests and log reload the page version troubleshoot"
        }
    }
}
