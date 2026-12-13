import Foundation

/// Keep plays private for one song (Spotify's taste-profile exclusion for a track): it plays as
/// usual, but its plays from now on stay out of history, stats, mixes, skips and scrobbles.
extension LocalLibrary {
    public static let privateSongLimit = 500

    public func isPrivateSong(_ videoId: String?) -> Bool {
        guard let videoId else { return false }
        return privateSongs.contains { $0.videoId == videoId }
    }

    /// Marks or unmarks a song (the oldest of over 500 go); returns whether it is now marked.
    @discardableResult
    public mutating func togglePrivateSong(_ item: MediaItem) -> Bool {
        guard let videoId = item.videoId else { return false }
        if let index = privateSongs.firstIndex(where: { $0.videoId == videoId }) {
            privateSongs.remove(at: index)
            return false
        }
        privateSongs.insert(item, at: 0)
        if privateSongs.count > Self.privateSongLimit { privateSongs.removeLast(privateSongs.count - Self.privateSongLimit) }
        return true
    }
}
