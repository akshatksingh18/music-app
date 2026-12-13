import AVFoundation
import Foundation
import MusicCore

/// Plays one saved song from its file on the phone (no page, no connection), reporting the same
/// `PlaybackState` the page does so the player screens, lock screen and history work unchanged.
@MainActor
final class SavedPlayer {
    private(set) var song: SavedSong?
    private var artwork: URL?
    private var player: AVPlayer?
    private var timeObserver: Any?
    private var endObserver: NSObjectProtocol?
    private var rateObserver: NSKeyValueObservation?

    /// Every second while it plays, and on each change.
    var onState: ((PlaybackState) -> Void)?
    /// The song played to its end.
    var onEnded: (() -> Void)?

    var isActive: Bool { song != nil }
    var isPlaying: Bool { player?.timeControlStatus == .playing || (player?.rate ?? 0) > 0 }

    /// Loads a song, paused; `resume()` starts it (after the audio session is set up for it).
    func load(_ song: SavedSong, url: URL, artwork: URL?) {
        stop()
        let item = AVPlayerItem(url: url)
        item.audioTimePitchAlgorithm = Self.pitchAlgorithm
        let player = AVPlayer(playerItem: item)
        self.song = song
        self.artwork = artwork
        self.player = player
        timeObserver = player.addPeriodicTimeObserver(forInterval: CMTime(seconds: 1, preferredTimescale: 10), queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.publish() }
        }
        endObserver = NotificationCenter.default.addObserver(forName: AVPlayerItem.didPlayToEndTimeNotification, object: item, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.publish()
                self?.onEnded?()
            }
        }
        // Pauses from iOS itself (a call, Siri) show at once.
        rateObserver = player.observe(\.rate) { [weak self] _, _ in
            Task { @MainActor in self?.publish() }
        }
        publish()
    }

    func resume() {
        guard let player else { return }
        if let item = player.currentItem, item.duration.isNumeric, player.currentTime() >= item.duration {
            player.seek(to: .zero)
        }
        player.defaultRate = Float(PlaybackSpeed.current)
        player.play()
        publish()
    }

    /// The speed changed: a song playing changes at once.
    /// Varispeed lets the pitch rise and fall with the speed, as a record played faster.
    private static var pitchAlgorithm: AVAudioTimePitchAlgorithm {
        PlaybackSpeed.pitchFollows ? .varispeed : .timeDomain
    }

    func applySpeed() {
        guard let player else { return }
        player.currentItem?.audioTimePitchAlgorithm = Self.pitchAlgorithm
        player.defaultRate = Float(PlaybackSpeed.current)
        if isPlaying { player.rate = player.defaultRate }
    }

    func pause() {
        player?.pause()
        publish()
    }

    func seek(to seconds: Double) {
        player?.seek(to: CMTime(seconds: max(0, seconds), preferredTimescale: 600)) { [weak self] _ in
            Task { @MainActor in self?.publish() }
        }
    }

    func stop() {
        player?.pause()
        if let timeObserver { player?.removeTimeObserver(timeObserver) }
        if let endObserver { NotificationCenter.default.removeObserver(endObserver) }
        rateObserver?.invalidate()
        timeObserver = nil
        endObserver = nil
        rateObserver = nil
        player = nil
        song = nil
        artwork = nil
    }

    var position: Double {
        guard let time = player?.currentTime(), time.isNumeric else { return 0 }
        return max(0, time.seconds)
    }

    /// The song as the page would describe it; the address names it so history and Resume work.
    var state: PlaybackState {
        var state = PlaybackState()
        guard let song else { return state }
        state.title = song.title
        state.artist = song.artist
        state.album = song.album
        state.artworkURL = artwork
        state.position = position
        if let item = player?.currentItem, item.duration.isNumeric, item.duration.seconds > 0 {
            state.duration = item.duration.seconds
        } else {
            state.duration = song.duration
        }
        state.isPlaying = isPlaying
        state.pageURL = "https://music.youtube.com/watch?v=\(song.videoId)"
        return state
    }

    private func publish() {
        guard isActive else { return }
        onState?(state)
    }
}
