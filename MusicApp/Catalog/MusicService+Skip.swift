import Foundation
import MusicCore

/// Next from the app's own buttons and swipe. A song left midway offers Undo (Overcast's undo
/// for an accidental skip), which goes back to it at the same place.
extension MusicService {
    func skipToNext() {
        let state = player.state
        let position = player.position(at: Date())
        player.control(.next)
        guard let videoId = state.videoId, SkipUndo.offers(position: position, duration: state.duration) else { return }
        library.notify("Skipped \(state.title.isEmpty ? "a song" : state.title)") { [weak self] in
            self?.undoSkip(videoId: videoId, at: position)
        }
    }

    /// Previous goes back to the skipped song; it moves to where it was once it plays. Previous
    /// after three seconds only restarts the song playing, so that comes first.
    private func undoSkip(videoId: String, at position: Double) {
        guard player.state.videoId != videoId else { return }
        player.pendingSeek = (videoId, SkipUndo.resumePosition(position))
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
