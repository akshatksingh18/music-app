import Foundation

/// Songs, artists and lists opened from Search, kept for its Recent searches (Spotify's list of
/// what was found, not only what was typed).
extension LocalLibrary {
    public static let foundLimit = 12

    /// Puts an opened result at the front, once.
    public mutating func recordFound(_ item: MediaItem) {
        guard !item.title.isEmpty else { return }
        recentFound.removeAll { $0.id == item.id }
        recentFound.insert(item, at: 0)
        if recentFound.count > Self.foundLimit { recentFound.removeLast(recentFound.count - Self.foundLimit) }
    }

    public mutating func forgetFound(_ item: MediaItem) {
        recentFound.removeAll { $0.id == item.id }
    }
}
