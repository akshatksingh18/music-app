import Foundation

/// Tidying and sharing a phone list (liked songs or a playlist).
extension LocalLibrary {
    /// Later copies in a list: the same song, or the same title by the same main artist under
    /// another ID (a Spotify import can match two versions), ignoring case and accents. The
    /// first copy stays.
    public static func duplicateOffsets(_ items: [MediaItem]) -> IndexSet {
        var seenIds = Set<String>()
        var seenSongs = Set<String>()
        var offsets = IndexSet()
        for (offset, item) in items.enumerated() {
            let song = normalized(item.title) + "\u{1}" + normalized(mainArtist(of: item))
            let isCopy = (item.videoId.map { seenIds.contains($0) } ?? false) || (!item.title.isEmpty && seenSongs.contains(song))
            if isCopy { offsets.insert(offset) }
            if let id = item.videoId { seenIds.insert(id) }
            if !item.title.isEmpty { seenSongs.insert(song) }
        }
        return offsets
    }

    /// A list as text to share: its name and song count, then "1. Title – Artist" lines.
    public static func shareText(name: String, items: [MediaItem]) -> String {
        let songs = items.filter(\.isTrack)
        let lines = songs.enumerated().map { index, item in
            let artist = item.artist.isEmpty ? mainArtist(of: item) : item.artist
            return "\(index + 1). \(item.title)" + (artist.isEmpty ? "" : " – \(artist)")
        }
        return ([name + " (\(songs.count) song\(songs.count == 1 ? "" : "s"))"] + lines).joined(separator: "\n")
    }
}
