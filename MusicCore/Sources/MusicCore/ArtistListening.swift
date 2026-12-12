import Foundation

/// How much Akshat played one artist, from the months kept (history, older months and a Spotify
/// import): an artist page's "You play most" songs and its play count.
public struct ArtistListening: Equatable, Sendable {
    public var plays = 0
    /// Their songs played most, most first.
    public var songs: [MonthSummary.Song] = []
    /// The first month with a play of theirs ("2025-03").
    public var firstMonth: String?

    public var isEmpty: Bool { plays == 0 }
}

extension LocalLibrary {
    /// The artist's plays across every month kept. A song counts when the artist is among its
    /// credited artists (or its artist page is `id`); a month keeps its top 50 songs, so songs
    /// played rarely long ago can be missing.
    public func listening(toArtist name: String, id: String?, limit: Int = 10, calendar: Calendar = .current) -> ArtistListening {
        let wanted = Self.normalized(name)
        guard !wanted.isEmpty || id != nil else { return ArtistListening() }
        var result = ArtistListening()
        var songs: [String: MonthSummary.Song] = [:]
        for month in listeningMonths(calendar: calendar) {
            let artistPlays = month.artists.first { Self.normalized($0.name) == wanted }?.plays ?? 0
            var songPlays = 0
            for song in month.songs where Self.isBy(song.item, wanted: wanted, id: id) {
                songs[song.item.videoId ?? song.item.id, default: MonthSummary.Song(item: song.item, plays: 0)].plays += song.plays
                songPlays += song.plays
            }
            let plays = max(artistPlays, songPlays)
            guard plays > 0 else { continue }
            result.plays += plays
            if result.firstMonth.map({ month.month < $0 }) ?? true { result.firstMonth = month.month }
        }
        result.songs = Array(songs.values
            .sorted { $0.plays != $1.plays ? $0.plays > $1.plays : $0.item.title < $1.item.title }
            .prefix(limit))
        return result
    }

    private static func isBy(_ item: MediaItem, wanted: String, id: String?) -> Bool {
        if let id, item.artistId == id { return true }
        return !wanted.isEmpty && artistNames(item.artist.isEmpty ? item.subtitle : item.artist).contains(wanted)
    }
}

extension LocalLibrary {
    /// How often songs of an album played, across every month kept: an album page's play line.
    /// A song counts when it names this album page, or this album's title by the same artist.
    public func plays(ofAlbum title: String, artist: String, id: String?, calendar: Calendar = .current) -> Int {
        let wantedTitle = Self.normalized(title), wantedArtist = Self.normalized(artist)
        guard !wantedTitle.isEmpty || id != nil else { return 0 }
        return listeningMonths(calendar: calendar).reduce(0) { total, month in
            total + month.songs.filter { song in
                if let id, song.item.albumId == id { return true }
                return !wantedTitle.isEmpty && Self.normalized(song.item.album) == wantedTitle
                    && (wantedArtist.isEmpty || Self.normalized(Self.mainArtist(of: song.item)) == wantedArtist)
            }.reduce(0) { $0 + $1.plays }
        }
    }
}
