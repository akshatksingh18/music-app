import AVFoundation
import MusicCore

/// Plays silence on a loop so iOS keeps the app itself running in the background and treats it
/// as the Now Playing app. The music plays in WebKit's own processes; this keeps the app awake to
/// watch them and to answer lock-screen presses. `KeepAlivePolicy` decides when it runs.
@MainActor
final class KeepAlive {
    private var player: AVAudioPlayer?

    var isRunning: Bool { player?.isPlaying ?? false }

    /// Starts or restarts the loop. Returns a message when it cannot.
    func start() -> String? {
        do {
            if player == nil {
                let player = try AVAudioPlayer(data: SilentAudio.wav(), fileTypeHint: AVFileType.wav.rawValue)
                player.numberOfLoops = -1
                player.volume = 1
                self.player = player
            }
            guard player?.play() == true else {
                player = nil  // the next start builds a fresh one
                return "the silent player did not start"
            }
            return nil
        } catch {
            return error.localizedDescription
        }
    }

    func stop() {
        player?.stop()
    }

    /// iOS restarted its audio services: the old player no longer plays, so the next start
    /// builds a new one.
    func discard() {
        player?.stop()
        player = nil
    }
}
