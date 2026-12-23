import AVFoundation
import Foundation
import MusicCore

/// Plays one saved song from its file on the phone (no page, no connection), reporting the same
/// `PlaybackState` the page does so the player screens, lock screen and history work unchanged.
@MainActor
final class SavedPlayer {
    private(set) var song: SavedSong?
    private var artwork: URL?
    private var url: URL?
    /// Started and not paused since: what a rebuild after an audio reset carries on.
    private var wantsToPlay = false
    private var player: AVPlayer?
    private var timeObserver: Any?
    private var endObserver: NSObjectProtocol?
    private var rateObserver: NSKeyValueObservation?
    private var statusObserver: NSKeyValueObservation?
    private var failObserver: NSObjectProtocol?
    private var failureReported = false
    /// The speed songs play at, set by `PlayerController`.
    var speed = PlaybackSpeed.usual

    /// Every second while it plays, and on each change.
    var onState: ((PlaybackState) -> Void)?
    /// The song played to its end.
    var onEnded: (() -> Void)?
    /// The file would not play (unreadable, or failing part way), once per song, with why.
    var onFailed: ((String) -> Void)?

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
        self.url = url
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
        let itemId = ObjectIdentifier(item)
        statusObserver = item.observe(\.status) { [weak self] item, _ in
            guard item.status == .failed else { return }
            let reason = item.error?.localizedDescription ?? "unreadable file"
            Task { @MainActor in self?.reportFailure(reason, of: itemId) }
        }
        failObserver = NotificationCenter.default.addObserver(forName: AVPlayerItem.failedToPlayToEndTimeNotification, object: item, queue: .main) { [weak self] note in
            let reason = (note.userInfo?[AVPlayerItemFailedToPlayToEndTimeErrorKey] as? Error)?.localizedDescription ?? "stopped part way"
            MainActor.assumeIsolated { self?.reportFailure(reason, of: itemId) }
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
        player.defaultRate = Float(speed)
        player.play()
        wantsToPlay = true
        publish()
    }

    /// iOS restarted its audio services, so the old `AVPlayer` no longer plays: load the song
    /// again in a new one at the same place, playing if it was.
    func rebuild() {
        guard let song, let url else { return }
        let place = position
        let playing = wantsToPlay
        load(song, url: url, artwork: artwork)
        seek(to: place)
        if playing { resume() }
    }

    /// The speed changed: a song playing changes at once.
    /// Varispeed lets the pitch rise and fall with the speed, as a record played faster.
    private static var pitchAlgorithm: AVAudioTimePitchAlgorithm {
        PlaybackSpeed.pitchFollows ? .varispeed : .timeDomain
    }

    func applySpeed() {
        guard let player else { return }
        player.currentItem?.audioTimePitchAlgorithm = Self.pitchAlgorithm
        player.defaultRate = Float(speed)
        if isPlaying { player.rate = player.defaultRate }
    }

    func pause() {
        player?.pause()
        wantsToPlay = false
        publish()
    }

    func seek(to seconds: Double) {
        player?.seek(to: CMTime(seconds: max(0, seconds), preferredTimescale: 600)) { [weak self] _ in
            Task { @MainActor in self?.publish() }
        }
    }

    /// Reports a failure of the song loaded now, once.
    private func reportFailure(_ reason: String, of itemId: ObjectIdentifier) {
        guard !failureReported, player?.currentItem.map(ObjectIdentifier.init) == itemId else { return }
        failureReported = true
        onFailed?(reason)
    }

    func stop() {
        player?.pause()
        if let timeObserver { player?.removeTimeObserver(timeObserver) }
        if let endObserver { NotificationCenter.default.removeObserver(endObserver) }
        if let failObserver { NotificationCenter.default.removeObserver(failObserver) }
        rateObserver?.invalidate()
        statusObserver?.invalidate()
        timeObserver = nil
        endObserver = nil
        failObserver = nil
        rateObserver = nil
        statusObserver = nil
        failureReported = false
        wantsToPlay = false
        player = nil
        song = nil
        artwork = nil
        url = nil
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

    /// Reports the song again (repeat changed).
    func report() { publish() }

    private func publish() {
        guard isActive else { return }
        onState?(state)
    }
}
