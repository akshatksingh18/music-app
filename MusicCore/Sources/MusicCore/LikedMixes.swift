import Foundation

/// Lists made from liked songs: Forgotten favourites (liked, not played lately) and an artist's
/// liked songs on their page.
extension Mixes {
    /// The newest liked songs, left out of Forgotten favourites (they are not forgotten yet).
    public static let newLikesKept = 20
    /// Days without a play before a liked song counts as forgotten.
    public static let forgottenDays = 30

    /// The newest liked songs (Apple Music's Recently Added); empty until there are more than
    /// that many, when the mix would only repeat Liked songs.
    public static func recentlyLiked(_ liked: [MediaItem], limit: Int = 25) -> [MediaItem] {
        liked.count > limit ? Array(liked.prefix(limit)) : []
    }

    /// Liked songs not played in the last 30 days, apart from the 20 liked last, in an order
    /// that changes once a day.
    public static func forgotten(liked: [MediaItem], history: [Play], now: Date, calendar: Calendar = .current,
                                 limit: Int = 50) -> [MediaItem] {
        let cutoff = now.addingTimeInterval(-Double(forgottenDays) * 86_400)
        let recent = Set(history.filter { $0.at >= cutoff }.compactMap(\.item.videoId))
        let candidates = liked.dropFirst(newLikesKept).filter { song in
            guard let id = song.videoId else { return false }
            return !recent.contains(id)
        }
        let day = Int((calendar.startOfDay(for: now).timeIntervalSince1970 / 86_400).rounded())
        var generator = DailyShuffle(seed: UInt64(max(day, 0)))
        return Array(candidates.shuffled(using: &generator).prefix(limit))
    }
}

extension LocalLibrary {
    /// Songs the phone has no play of: none in the 90 days of history or in any month's top
    /// songs (liked songs imported from Spotify, liked and never played). Order kept.
    public func notPlayedYet(_ items: [MediaItem]) -> [MediaItem] {
        var played = Set(history.compactMap { $0.item.videoId })
        for month in months {
            played.formUnion(month.songs.compactMap { $0.item.videoId })
        }
        return items.filter { song in
            guard let id = song.videoId else { return false }
            return !played.contains(id)
        }
    }

    /// The main artists of the liked songs, most liked first (then by name), for Siri's
    /// "Play my <artist> songs".
    public var likedArtists: [(name: String, songs: Int)] {
        var counts: [String: (name: String, songs: Int)] = [:]
        for song in liked {
            let name = Self.mainArtist(of: song)
            let key = Self.normalized(name)
            guard !key.isEmpty else { continue }
            counts[key, default: (name, 0)].songs += 1
        }
        return counts.values.sorted {
            $0.songs != $1.songs ? $0.songs > $1.songs : $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
        }
    }

    /// Liked songs by an artist (the same artist page, or the artist's name among a song's
    /// credited artists), newest liked first.
    public func likedSongs(byArtist name: String, id: String?) -> [MediaItem] {
        let wanted = Self.normalized(name)
        guard !wanted.isEmpty || id != nil else { return [] }
        return liked.filter { Self.isBy($0, artist: wanted, id: id) }
    }
}

/// A seeded shuffle (SplitMix64): the same day gives the same order.
struct DailyShuffle: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) { state = seed }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
