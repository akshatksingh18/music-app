import AppIntents
import Foundation
import MusicCore

// Siri and Shortcuts actions. They live in the app itself (no extension, so nothing extra to
// sign): actions that start music open the app and wait for the page; the remote-control ones
// (Shared/RemoteIntents.swift, and the sleep timer) work in the background while it plays.

enum MusicIntentError: Error, CustomLocalizedStringResourceConvertible {
    case notReady
    case empty(String)

    var localizedStringResource: LocalizedStringResource {
        switch self {
        case .notReady: "YouTube Music did not finish loading. Open the app and try again."
        case .empty(let message): "\(message)"
        }
    }
}

@MainActor
private func readyModel() async throws -> AppModel {
    let model = AppModel.shared
    guard await model.music.waitUntilReady() else { throw MusicIntentError.notReady }
    return model
}

// MARK: Starting music

struct PlayLikedSongsIntent: AppIntent {
    static let title: LocalizedStringResource = "Play Liked Songs"
    static let description = IntentDescription("Plays the songs you liked in Music App.")
    static let openAppWhenRun = true

    @Parameter(title: "Shuffle", default: true)
    var shuffle: Bool

    static var parameterSummary: some ParameterSummary {
        Summary("Play liked songs, shuffled: \(\.$shuffle)")
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        let model = try await readyModel()
        guard model.music.playLiked(shuffled: shuffle) else { throw MusicIntentError.empty("You have no liked songs yet.") }
        return .result()
    }
}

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
}

/// Reads the saved library file, so listing playlists never starts the player.
struct PlaylistQuery: EntityStringQuery {
    private var all: [PlaylistEntity] {
        (LibraryStore.saved()?.playlists ?? []).map(PlaylistEntity.init)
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

struct PlayLikedArtistIntent: AppIntent {
    static let title: LocalizedStringResource = "Play Liked Songs by Artist"
    static let description = IntentDescription("Plays the songs you liked by one artist.")
    static let openAppWhenRun = true

    @Parameter(title: "Artist")
    var artist: LikedArtistEntity

    @Parameter(title: "Shuffle", default: true)
    var shuffle: Bool

    static var parameterSummary: some ParameterSummary {
        Summary("Play my \(\.$artist) songs, shuffled: \(\.$shuffle)")
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        let model = try await readyModel()
        guard model.music.playLiked(byArtist: artist.id, shuffled: shuffle) else {
            throw MusicIntentError.empty("You have no liked songs by \(artist.id).")
        }
        return .result()
    }
}

struct PlayPlaylistIntent: AppIntent {
    static let title: LocalizedStringResource = "Play Playlist"
    static let description = IntentDescription("Plays one of your playlists in Music App.")
    static let openAppWhenRun = true

    @Parameter(title: "Playlist")
    var playlist: PlaylistEntity

    @Parameter(title: "Shuffle", default: false)
    var shuffle: Bool

    static var parameterSummary: some ParameterSummary {
        Summary("Play \(\.$playlist), shuffled: \(\.$shuffle)")
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        let model = try await readyModel()
        guard model.music.playLocalPlaylist(playlist.id, shuffled: shuffle) != nil else {
            throw MusicIntentError.empty("That playlist is empty or was deleted.")
        }
        return .result()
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
    ]
}

extension TopSongsPeriod: AppEnum {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Period"
    static let caseDisplayRepresentations: [TopSongsPeriod: DisplayRepresentation] = [
        .lastMonth: "the last 30 days",
        .thisMonth: "this month",
        .thisYear: "this year",
    ]
}

/// Plays the songs played most over the last 30 days, this month or this year.
struct PlayTopSongsIntent: AppIntent {
    static let title: LocalizedStringResource = "Play My Top Songs"
    static let description = IntentDescription("Plays the songs you played most over the last 30 days, this month or this year.")
    static let openAppWhenRun = true

    @Parameter(title: "Period", default: .lastMonth)
    var period: TopSongsPeriod

    static var parameterSummary: some ParameterSummary {
        Summary("Play my top songs of \(\.$period)")
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        let model = try await readyModel()
        guard model.music.playTopSongs(period) != nil else {
            throw MusicIntentError.empty("Nothing was played then yet.")
        }
        return .result()
    }
}

struct PlayMixIntent: AppIntent {
    static let title: LocalizedStringResource = "Play a Mix"
    static let description = IntentDescription("Plays a mix made on the phone from what you listen to.")
    static let openAppWhenRun = true

    @Parameter(title: "Mix", default: .timeOfDay)
    var mix: MusicMix

    static var parameterSummary: some ParameterSummary {
        Summary("Play \(\.$mix)")
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        let model = try await readyModel()
        // Discover is made once a week when Home loads; Siri may come first.
        if mix == .discover { await model.music.loadDiscover() }
        guard model.music.play(mix: mix) != nil else {
            throw MusicIntentError.empty("Listen a little more first: that mix needs more history.")
        }
        return .result()
    }
}

struct ResumeMusicIntent: AppIntent {
    static let title: LocalizedStringResource = "Resume Music"
    static let description = IntentDescription("Carries on with the song paused, or the last song played.")
    static let openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult {
        let model = try await readyModel()
        guard model.music.resume() != nil else { throw MusicIntentError.empty("Nothing has played yet.") }
        return .result()
    }
}

/// Plays the downloads from the phone: no waiting for the page, so it works with no connection.
struct PlayDownloadsIntent: AppIntent {
    static let title: LocalizedStringResource = "Play Downloads"
    static let description = IntentDescription("Plays the songs downloaded to this phone, also with no connection.")
    static let openAppWhenRun = true

    @Parameter(title: "Shuffle", default: true)
    var shuffle: Bool

    static var parameterSummary: some ParameterSummary {
        Summary("Play downloads, shuffled: \(\.$shuffle)")
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        let model = AppModel.shared
        guard !model.player.downloads.songs.isEmpty else { throw MusicIntentError.empty("Nothing is downloaded yet.") }
        model.music.playDownloads(shuffled: shuffle)
        return .result()
    }
}

struct SearchAndPlayIntent: AppIntent {
    static let title: LocalizedStringResource = "Search and Play"
    static let description = IntentDescription("Finds a song on YouTube Music and plays it with its radio.")
    static let openAppWhenRun = true

    @Parameter(title: "Song", requestValueDialog: "What should I play?")
    var query: String

    static var parameterSummary: some ParameterSummary {
        Summary("Search for \(\.$query) and play it")
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        let model = try await readyModel()
        guard try await model.music.searchAndPlay(query) != nil else {
            throw MusicIntentError.empty("YouTube Music found no song for that.")
        }
        return .result()
    }
}

// MARK: Remote control

// Play/pause, next, previous and like live in Shared/RemoteIntents.swift, shared with the
// Control Center controls.

struct SleepTimerIntent: AppIntent {
    static let title: LocalizedStringResource = "Set Sleep Timer"
    static let description = IntentDescription("Pauses the music after some minutes; zero turns the timer off.")

    @Parameter(title: "Minutes", default: 30, inclusiveRange: (0, 240))
    var minutes: Int

    static var parameterSummary: some ParameterSummary {
        Summary("Pause music in \(\.$minutes) minutes")
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let music = AppModel.shared.music
        guard minutes > 0 else {
            music.setSleepTimer(nil)
            return .result(dialog: "Sleep timer off.")
        }
        music.setSleepTimer(.at(Date().addingTimeInterval(Double(minutes) * 60)))
        return .result(dialog: "The music will pause in \(minutes) minutes.")
    }
}

// MARK: Siri phrases

struct MusicAppShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: PlayLikedSongsIntent(),
            phrases: [
                "Play my liked songs in \(.applicationName)",
                "Shuffle my liked songs in \(.applicationName)",
            ],
            shortTitle: "Liked Songs",
            systemImageName: "heart.fill"
        )
        AppShortcut(
            intent: PlayPlaylistIntent(),
            phrases: [
                "Play \(\.$playlist) in \(.applicationName)",
                "Play my \(\.$playlist) playlist in \(.applicationName)",
            ],
            shortTitle: "Play Playlist",
            systemImageName: "music.note.list"
        )
        AppShortcut(
            intent: PlayLikedArtistIntent(),
            phrases: [
                "Play my \(\.$artist) songs in \(.applicationName)",
                "Shuffle my \(\.$artist) songs in \(.applicationName)",
            ],
            shortTitle: "Liked by Artist",
            systemImageName: "music.mic"
        )
        AppShortcut(
            intent: PlayMixIntent(),
            phrases: [
                "Play \(\.$mix) in \(.applicationName)",
                "Play a mix in \(.applicationName)",
            ],
            shortTitle: "Play a Mix",
            systemImageName: "sparkles"
        )
        AppShortcut(
            intent: PlayTopSongsIntent(),
            phrases: [
                "Play my top songs in \(.applicationName)",
                "Play my top songs of \(\.$period) in \(.applicationName)",
            ],
            shortTitle: "Top Songs",
            systemImageName: "chart.bar"
        )
        AppShortcut(
            intent: PlayDownloadsIntent(),
            phrases: [
                "Play my downloads in \(.applicationName)",
                "Shuffle my downloads in \(.applicationName)",
            ],
            shortTitle: "Downloads",
            systemImageName: "arrow.down.circle"
        )
        AppShortcut(
            intent: ResumeMusicIntent(),
            phrases: [
                "Resume \(.applicationName)",
                "Carry on with \(.applicationName)",
            ],
            shortTitle: "Resume",
            systemImageName: "play.fill"
        )
        AppShortcut(
            intent: SearchAndPlayIntent(),
            phrases: [
                "Search and play in \(.applicationName)",
                "Find a song in \(.applicationName)",
            ],
            shortTitle: "Search and Play",
            systemImageName: "magnifyingglass"
        )
        AppShortcut(
            intent: LikeSongIntent(),
            phrases: [
                "Like this song in \(.applicationName)",
                "Save this song in \(.applicationName)",
            ],
            shortTitle: "Like Song",
            systemImageName: "heart"
        )
        AppShortcut(
            intent: SleepTimerIntent(),
            phrases: [
                "Set a sleep timer in \(.applicationName)",
            ],
            shortTitle: "Sleep Timer",
            systemImageName: "moon.zzz"
        )
    }
}
