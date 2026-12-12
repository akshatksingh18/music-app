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
    /// This month a year ago, when it has songs (the app's own months or a Spotify import):
    /// Home's "A year ago" card.
    public func yearAgo(now: Date, calendar: Calendar = .current) -> MonthSummary? {
        guard let then = calendar.date(byAdding: .year, value: -1, to: now) else { return nil }
        let key = MonthSummary.key(of: then, calendar: calendar)
        return listeningMonths(calendar: calendar).first { $0.month == key && !$0.songs.isEmpty }
    }

    /// The artists with the most liked songs (at least `minimum` each), most first: Liked
    /// songs' artist chips.
    public func likedArtists(limit: Int = 8, minimum: Int = 3) -> [String] {
        var counts: [String: (name: String, count: Int, first: Int)] = [:]
        for (index, item) in liked.enumerated() {
            let name = Self.mainArtist(of: item)
            let key = Self.normalized(name)
            guard !key.isEmpty else { continue }
            counts[key, default: (name, 0, index)].count += 1
        }
        return counts.values.filter { $0.count >= minimum }
            .sorted { $0.count != $1.count ? $0.count > $1.count : $0.first < $1.first }
            .prefix(limit)
            .map(\.name)
    }

    /// Liked songs whose main artist is `name`.
    public func liked(byArtist name: String) -> [MediaItem] {
        let key = Self.normalized(name)
        return liked.filter { Self.normalized(Self.mainArtist(of: $0)) == key }
    }
}
