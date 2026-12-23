import Foundation

/// What a playlist's songs did in the 90 days of history kept (its Insights page): plays and
/// minutes wherever they were played from, the songs played most, how much of the list each
/// artist is, and the songs never played.
public struct PlaylistInsights: Equatable, Sendable {
    public struct ArtistShare: Equatable, Identifiable, Sendable {
        public var name: String
        public var songs: Int
        /// Of the playlist's songs, 0 to 1.
        public var share: Double
        public var id: String { name }
    }

    public var plays: Int
    public var minutes: Int
    public var lastPlayed: Date?
    /// The songs played, most first; ties keep the playlist's order.
    public var topSongs: [SongPlays]
    /// The main artists, most songs first; ties keep the playlist's order.
    public var artists: [ArtistShare]
    /// Songs with no play in the history or in any month's top songs, in the playlist's order.
    public var neverPlayed: [MediaItem]

    public init(of items: [MediaItem], in library: LocalLibrary) {
        var seen = Set<String>()
        let songs = items.filter { $0.videoId.map { seen.insert($0).inserted } ?? false }
        var counts: [String: Int] = [:]
        var seconds: TimeInterval = 0
        var last: Date?
        for play in library.history {
            guard let id = play.item.videoId, seen.contains(id) else { continue }
            counts[id, default: 0] += 1
            seconds += play.item.duration ?? ListeningStats.assumedSeconds
            last = max(last ?? play.at, play.at)
        }
        plays = counts.values.reduce(0, +)
        minutes = Int((seconds / 60).rounded())
        lastPlayed = last
        let played: [(place: Int, song: SongPlays)] = songs.enumerated().compactMap { place, item in
            guard let id = item.videoId, let plays = counts[id] else { return nil }
            return (place, SongPlays(item: item, plays: plays))
        }
        topSongs = played
            .sorted { $0.song.plays != $1.song.plays ? $0.song.plays > $1.song.plays : $0.place < $1.place }
            .map { $0.song }
        artists = LocalLibrary.mainArtists(in: songs).map {
            ArtistShare(name: $0.name, songs: $0.count, share: Double($0.count) / Double(songs.count))
        }
        neverPlayed = library.notPlayedYet(songs)
    }
}
