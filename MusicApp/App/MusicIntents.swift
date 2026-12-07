import AppIntents
import Foundation
import MusicCore

// Siri and Shortcuts actions. They live in the app itself (no extension, so nothing extra to
// sign): actions that start music open the app and wait for the page; the remote-control ones
// (play/pause, next, like, sleep timer) work in the background while the app is playing.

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
        .recent: "Recently played",
    ]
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

struct PlayPauseIntent: AppIntent {
    static let title: LocalizedStringResource = "Play or Pause Music"
    static let description = IntentDescription("Pauses Music App, or carries on playing.")

    @MainActor
    func perform() async throws -> some IntentResult {
        AppModel.shared.player.control(.toggle)
        return .result()
    }
}

struct NextSongIntent: AppIntent {
    static let title: LocalizedStringResource = "Next Song"
    static let description = IntentDescription("Skips to the next song in Music App.")

    @MainActor
    func perform() async throws -> some IntentResult {
        AppModel.shared.player.control(.next)
        return .result()
    }
}

struct LikeSongIntent: AppIntent {
    static let title: LocalizedStringResource = "Like This Song"
    static let description = IntentDescription("Adds the song playing to your liked songs.")

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let model = AppModel.shared
        guard let song = model.music.current ?? model.player.state.item else {
            return .result(dialog: "Nothing is playing.")
        }
        if model.library.isLiked(song.videoId) {
            return .result(dialog: "\(song.title) is already in your liked songs.")
        }
        model.library.toggleLike(song)
        return .result(dialog: "Liked \(song.title).")
    }
}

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
            intent: PlayMixIntent(),
            phrases: [
                "Play \(\.$mix) in \(.applicationName)",
                "Play a mix in \(.applicationName)",
            ],
            shortTitle: "Play a Mix",
            systemImageName: "sparkles"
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
