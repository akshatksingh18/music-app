import Foundation
import MusicCore

/// Next from the app's own buttons and swipe. A song left midway offers Undo (Overcast's undo
/// for an accidental skip), which goes back to it at the same place.
extension MusicService {
    func skipToNext() {
        // Before anything plays: on to the next song of the list left, or the last song itself.
        if resumeSong != nil {
            if upNext.next == nil { resume() } else {
                playingFrom = upNext.contextName
                nextAfterSaved()
            }
            return
        }
        let state = player.state
        let position = player.position(at: Date())
        let skippedAt = Date()
        player.control(.next)
        guard let videoId = state.videoId, SkipUndo.offers(position: position, duration: state.duration) else { return }
        library.notify("Skipped \(state.title.isEmpty ? "a song" : state.title)") { [weak self] in
            self?.undoSkip(videoId: videoId, at: position, skippedAt: skippedAt)
        }
    }

    /// Previous from the app's own buttons: past three seconds it restarts the song.
    func skipToPrevious() {
        if resumeSong != nil { resume() } else { player.control(.previous) }
    }

    /// A swipe on the artwork, mini player or car mode: the song before, however far this one is (as Spotify).
    func swipeToPrevious() {
        if resumeSong != nil { resume() } else { goToPreviousSong() }
    }

    /// Previous goes back to the skipped song; it moves to where it was once it plays, and the
    /// skip leaves Songs you skip.
    private func undoSkip(videoId: String, at position: Double, skippedAt: Date) {
        library.forgetSkip(of: videoId, since: skippedAt)
        guard player.state.videoId != videoId else { return }
        player.pendingSeek = (videoId, SkipUndo.resumePosition(position))
        goToPreviousSong()
    }

    /// Previous after three seconds only restarts the song playing, so that comes first.
    private func goToPreviousSong() {
        guard player.position(at: Date()) > 3 else {
            player.control(.previous)
            return
        }
        player.send(.seek(0))
        Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(600))
            self?.player.control(.previous)
        }
    }
}
