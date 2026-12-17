/// Home's top grid (Spotify's eight tiles): lists played lately first, then the others in the
/// order given (Liked songs, phone playlists, saved lists, followed artists), each once, so the
/// grid is full of covers even before much has been played.
public enum HomeTiles {
    public static let count = 8

    public static func pick(_ groups: [[MediaItem]], limit: Int = count) -> [MediaItem] {
        var seen = Set<String>()
        var tiles: [MediaItem] = []
        for item in groups.joined() where tiles.count < limit {
            guard seen.insert(LocalLibrary.listKey(item)).inserted else { continue }
            tiles.append(item)
        }
        return tiles
    }

    /// A mix card's colour band (Spotify's daily mixes): one of `palette` colours, the same for a
    /// title every launch (`hashValue` changes between launches).
    public static func band(for title: String, palette: Int) -> Int {
        guard palette > 0 else { return 0 }
        return title.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0xFFFF } % palette
    }
}
