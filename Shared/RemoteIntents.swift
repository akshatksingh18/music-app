import AppIntents
import Foundation
#if !MUSIC_CONTROLS
import MusicCore
#endif

// The remote-control actions, used by Siri and Shortcuts in the app and by the Control Center
// and lock-screen controls (MusicControls extension). Compiled into both: as audio-playback
// actions, iOS runs them in the app's process, so the extension's copy never does the work.

struct PlayPauseIntent: AudioPlaybackIntent {
    static let title: LocalizedStringResource = "Play or Pause Music"
    static let description = IntentDescription("Pauses Music App, or carries on playing.")

    @MainActor
    func perform() async throws -> some IntentResult {
        #if !MUSIC_CONTROLS
        let model = AppModel.shared
        if model.player.state.title.isEmpty {
            // Started from a control with nothing loaded: wait for the page, then resume.
            if await model.music.waitUntilReady() { _ = model.music.resume() }
        } else {
            model.player.control(.toggle)
        }
        #endif
        return .result()
    }
}

struct NextSongIntent: AudioPlaybackIntent {
    static let title: LocalizedStringResource = "Next Song"
    static let description = IntentDescription("Skips to the next song in Music App.")

    @MainActor
    func perform() async throws -> some IntentResult {
        #if !MUSIC_CONTROLS
        AppModel.shared.player.control(.next)
        #endif
        return .result()
    }
}

struct PreviousSongIntent: AudioPlaybackIntent {
    static let title: LocalizedStringResource = "Previous Song"
    static let description = IntentDescription("Goes back a song in Music App, or to the start of this one.")

    @MainActor
    func perform() async throws -> some IntentResult {
        #if !MUSIC_CONTROLS
        AppModel.shared.player.control(.previous)
        #endif
        return .result()
    }
}

struct LikeSongIntent: AudioPlaybackIntent {
    static let title: LocalizedStringResource = "Like This Song"
    static let description = IntentDescription("Adds the song playing to your liked songs.")

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        #if !MUSIC_CONTROLS
        let model = AppModel.shared
        guard let song = model.music.current ?? model.player.state.item else {
            return .result(dialog: "Nothing is playing.")
        }
        if model.library.isLiked(song.videoId) {
            return .result(dialog: "\(song.title) is already in your liked songs.")
        }
        model.library.toggleLike(song)
        return .result(dialog: "Liked \(song.title).")
        #else
        return .result(dialog: "")
        #endif
    }
}
