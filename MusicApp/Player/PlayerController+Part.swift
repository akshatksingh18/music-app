import Foundation
import MusicCore

/// Repeat a part: playback goes back to the part's start each time it reaches its end, for the
/// page's songs and downloads alike, in the background too.
extension PlayerController {
    func startPart() {
        guard let videoId = state.videoId, state.duration > 0, !state.adShowing else { return }
        part = RepeatPart(videoId: videoId, start: position(at: Date()))
    }

    /// Ends the part here and plays it from its start; false when it is too short.
    func endPart() -> Bool {
        guard part?.finish(at: position(at: Date()), duration: state.duration) == true, let part else { return false }
        record("Repeating \(Int(part.start))–\(Int(part.end ?? 0)) s")
        send(.seek(part.start))
        followPart()
        return true
    }

    func clearPart() {
        partTask?.cancel()
        part = nil
    }

    /// Called with each report from the page or the saved song: waits for the part's end, or
    /// forgets the part once another song plays.
    func followPart() {
        partTask?.cancel()
        guard let part else { return }
        guard state.videoId == part.videoId else {
            if state.videoId != nil { self.part = nil }
            return
        }
        guard state.isPlaying, !state.adShowing, let wait = part.wait(from: position(at: Date()), speed: speed) else { return }
        partTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(wait))
            guard !Task.isCancelled, let self, self.part == part, state.videoId == part.videoId, state.isPlaying else { return }
            send(.seek(part.start))
        }
    }
}
