import Foundation

/// A radio from several artists (Create → Radio from artists): who can be picked, and the songs it
/// starts from.
extension LocalLibrary {
    /// A radio grows from at most this many songs, so at most this many artists.
    public static let radioArtistLimit = 4

    /// The artists with songs on the phone, the ones with most first, with a picture: their own when
    /// followed, else a song's cover.
    public func radioArtists() -> [MediaItem] {
        let songs = radioSongs
        var covers: [String: URL] = [:]
        for song in songs.reversed() { covers[Self.normalized(Self.mainArtist(of: song))] = song.thumbnail }
        for artist in followed { covers[Self.normalized(artist.title)] = artist.thumbnail }
        return Self.mainArtists(in: songs).map {
            MediaItem(kind: .artist, title: $0.name, thumbnail: covers[Self.normalized($0.name)])
        }
    }

    /// Up to four of the artists' songs, taken from each in turn, others each time.
    public func radioSeeds(artists: [String]) -> [MediaItem] {
        let songs = radioSongs
        let each = artists.map { name in
            let wanted = Self.normalized(name)
            return songs.filter { Self.normalized(Self.mainArtist(of: $0)) == wanted }.shuffled()
        }
        return PlaylistSuggestions.pick(from: each, excluding: [], limit: Self.radioArtistLimit)
    }

    private var radioSongs: [MediaItem] {
        var seen = Set<String>()
        return playable(liked + playlists.flatMap(\.items) + history.map(\.item))
            .filter { $0.videoId.map { seen.insert($0).inserted } ?? false }
    }
}
