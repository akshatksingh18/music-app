import Foundation

/// Albums played most in a period, for Stats.
public struct AlbumPlays: Hashable, Sendable, Identifiable {
    public var title: String
    public var artist: String
    public var plays: Int
    /// A song from it: its artwork and album page.
    public var sample: MediaItem

    public var id: String { sample.albumId ?? "\(title)|\(artist)" }

    /// The albums of these plays, most played first (ties: the one played first), at most `limit`.
    static func top(of plays: [Play], limit: Int = 10) -> [AlbumPlays] {
        var counts: [String: AlbumPlays] = [:]
        var order: [String] = []
        for play in plays {
            let album = play.item.album.trimmingCharacters(in: .whitespaces)
            guard !album.isEmpty else { continue }
            let artist = LocalLibrary.mainArtist(of: play.item)
            let key = play.item.albumId ?? LocalLibrary.normalized(album) + "|" + LocalLibrary.normalized(artist)
            if counts[key] == nil {
                counts[key] = AlbumPlays(title: album, artist: artist, plays: 0, sample: play.item)
                order.append(key)
            }
            counts[key]?.plays += 1
        }
        return order.enumerated()
            .sorted { lhs, rhs in
                let left = counts[lhs.element]!.plays, right = counts[rhs.element]!.plays
                return left != right ? left > right : lhs.offset < rhs.offset
            }
            .prefix(limit)
            .map { counts[$0.element]! }
    }
}

extension LocalLibrary {
    /// The artists with the most liked songs (at least `minimum` each), most first: Liked
    /// songs' artist chips.
    public func likedArtists(limit: Int = 8, minimum: Int = 3) -> [String] {
        Self.artistChips(for: liked, limit: limit, minimum: minimum)
    }

    /// A list's artist chips: its main artists with at least `minimum` songs, most first.
    public static func artistChips(for items: [MediaItem], limit: Int = 8, minimum: Int = 3) -> [String] {
        mainArtists(in: items).filter { $0.count >= minimum }.prefix(limit).map(\.name)
    }

    /// The songs an artist chip shows: those the artist is credited on, features too.
    public static func songs(in items: [MediaItem], byArtist name: String) -> [MediaItem] {
        let wanted = normalized(name)
        return items.filter { isBy($0, artist: wanted, id: nil) }
    }

    /// Each song's main artist with how many of the songs are theirs, most first (ties: the one
    /// listed first).
    static func mainArtists(in items: [MediaItem]) -> [(name: String, count: Int)] {
        var counts: [String: (name: String, count: Int, first: Int)] = [:]
        for (index, item) in items.enumerated() {
            let name = mainArtist(of: item)
            let key = normalized(name)
            guard !key.isEmpty else { continue }
            counts[key, default: (name, 0, index)].count += 1
        }
        return counts.values
            .sorted { $0.count != $1.count ? $0.count > $1.count : $0.first < $1.first }
            .map { ($0.name, $0.count) }
    }
}
