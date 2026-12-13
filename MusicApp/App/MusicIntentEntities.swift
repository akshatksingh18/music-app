import AppIntents
import Foundation
import MusicCore

// What Siri and Shortcuts actions pick from (`MusicIntents`): phone and smart playlists, liked artists
// read from the saved library file, and the mixes and top-songs periods.

struct PlaylistEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Playlist"
    static let defaultQuery = PlaylistQuery()

    let id: UUID
    let name: String
    let songs: Int

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(name)", subtitle: "\(songs) songs")
    }

    init(_ playlist: LocalPlaylist) {
        id = playlist.id
        name = playlist.name
        songs = playlist.items.count
    }

    init(_ smart: SmartPlaylist, in library: LocalLibrary) {
        id = smart.id
        name = smart.name
        songs = library.songs(of: smart, now: Date()).count
    }
}

/// Reads the saved library file, so listing playlists never starts the player.
struct PlaylistQuery: EntityStringQuery {
    /// Phone playlists, then smart playlists.
    private var all: [PlaylistEntity] {
        guard let library = LibraryStore.saved() else { return [] }
        return library.playlists.map(PlaylistEntity.init) + library.smartPlaylists.map { PlaylistEntity($0, in: library) }
    }

    func entities(for identifiers: [UUID]) async throws -> [PlaylistEntity] {
        all.filter { identifiers.contains($0.id) }
    }

    func entities(matching string: String) async throws -> [PlaylistEntity] {
        all.filter { $0.name.localizedCaseInsensitiveContains(string) }
    }

    func suggestedEntities() async throws -> [PlaylistEntity] {
        all
    }
}

/// An artist of the liked songs, for "Play my <artist> songs".
struct LikedArtistEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Artist"
    static let defaultQuery = LikedArtistQuery()

    let id: String
    let songs: Int

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(id)", subtitle: "\(songs) liked songs")
    }
}

/// Reads the saved library file, so listing artists never starts the player.
struct LikedArtistQuery: EntityStringQuery {
    private var all: [LikedArtistEntity] {
        (LibraryStore.saved()?.likedArtists ?? []).map { LikedArtistEntity(id: $0.name, songs: $0.songs) }
    }

    func entities(for identifiers: [String]) async throws -> [LikedArtistEntity] {
        all.filter { identifiers.contains($0.id) }
    }

    func entities(matching string: String) async throws -> [LikedArtistEntity] {
        all.filter { $0.id.localizedCaseInsensitiveContains(string) }
    }

    /// The 50 most liked, so Siri's list stays short.
    func suggestedEntities() async throws -> [LikedArtistEntity] {
        Array(all.prefix(50))
    }
}

extension MusicMix: AppEnum {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Mix"
    static let caseDisplayRepresentations: [MusicMix: DisplayRepresentation] = [
        .timeOfDay: "Mix for this time of day",
        .onRepeat: "On repeat",
        .rediscover: "Rediscover",
        .forgotten: "Forgotten favourites",
        .recent: "Recently played",
        .discover: "Discover",
        .recentlyLiked: "Recently liked",
        .yearAgo: "A year ago",
        .newFinds: "New finds",
    ]
}

extension TopSongsPeriod: AppEnum {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Period"
    static let caseDisplayRepresentations: [TopSongsPeriod: DisplayRepresentation] = [
        .lastMonth: "the last 30 days",
        .thisMonth: "this month",
        .thisYear: "this year",
        .allTime: "all time",
    ]
}
