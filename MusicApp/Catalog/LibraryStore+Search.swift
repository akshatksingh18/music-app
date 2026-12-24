import Foundation
import MusicCore

/// Recent searches: the words typed and the results opened.
extension LibraryStore {
    /// Off in Settings → Privacy & history: searches are neither kept nor shown.
    static let rememberSearchesKey = "rememberSearches"

    /// Keeps a search unless searches are not remembered or a private session is on.
    func recordSearch(_ query: String) {
        guard remembersSearches else { return }
        update { $0.recordSearch(query) }
    }

    /// Keeps a result opened from Search, under the same rule.
    func recordFound(_ item: MediaItem) {
        guard remembersSearches else { return }
        update { $0.recordFound(item) }
    }

    func forgetFound(_ item: MediaItem) { update { $0.forgetFound(item) } }

    func forgetSearch(_ query: String) { update { $0.forgetSearch(query) } }

    func clearRecentSearches() {
        update {
            $0.recentSearches = []
            $0.recentFound = []
        }
    }

    private var remembersSearches: Bool {
        let defaults = UserDefaults.standard
        return defaults.object(forKey: Self.rememberSearchesKey) as? Bool ?? true
            && (defaults.object(forKey: MusicService.privateUntilKey) as? Date ?? .distantPast) <= Date()
    }
}
