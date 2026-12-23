import Foundation
import MediaPlayer
import UIKit

/// The lock screen and Control Center: track info and artwork out, button presses in.
@MainActor
final class NowPlayingCenter {
    enum Command: Equatable {
        case play, pause, toggle, next, previous
        case seek(Double)

        var name: String {
            switch self {
            case .play: "play"
            case .pause: "pause"
            case .toggle: "play/pause"
            case .next: "next"
            case .previous: "previous"
            case .seek: "scrub"
            }
        }
    }

    private var handler: ((Command) -> Void)?
    private var targets: [(MPRemoteCommand, Any)] = []
    private var published: PlaybackState?
    private var publishedAt = Date.distantPast
    /// The speed songs play at, so the lock screen's clock keeps step; a new one is told at once.
    var speed = PlaybackSpeed.usual {
        didSet { if speed != oldValue { published = nil } }
    }
    private var artworkURL: URL?
    private var artwork: MPMediaItemArtwork?
    private var artworkTask: Task<Void, Never>?

    var isEnabled: Bool { handler != nil }

    func enable(_ handler: @escaping (Command) -> Void) {
        disable()
        self.handler = handler
        let center = MPRemoteCommandCenter.shared()
        add(center.playCommand) { _ in .play }
        add(center.pauseCommand) { _ in .pause }
        add(center.togglePlayPauseCommand) { _ in .toggle }
        add(center.nextTrackCommand) { _ in .next }
        add(center.previousTrackCommand) { _ in .previous }
        add(center.changePlaybackPositionCommand) { event in
            (event as? MPChangePlaybackPositionCommandEvent).map { .seek($0.positionTime) }
        }
    }

    func disable() {
        for (command, target) in targets {
            command.removeTarget(target)
            command.isEnabled = false
        }
        targets = []
        handler = nil
        published = nil
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
    }

    /// Publishes the state when something other than the clock changed, or when the position
    /// drifted from where the lock screen's own clock would be.
    func update(_ state: PlaybackState) {
        guard isEnabled else { return }
        loadArtwork(state.artworkURL)
        if let published, Self.sameExceptPosition(published, state) {
            let elapsed = published.isPlaying ? Date().timeIntervalSince(publishedAt) * speed : 0
            if abs(published.position + elapsed - state.position) < 2 { return }
        }
        publish(state)
    }

    private func publish(_ state: PlaybackState) {
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: state.adShowing ? "Skipping an ad" : (state.title.isEmpty ? "Music App" : state.title),
            MPMediaItemPropertyArtist: state.artist,
            MPMediaItemPropertyAlbumTitle: state.album,
            MPMediaItemPropertyPlaybackDuration: state.duration,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: state.position,
            MPNowPlayingInfoPropertyPlaybackRate: state.isPlaying ? speed : 0.0,
            MPNowPlayingInfoPropertyMediaType: MPNowPlayingInfoMediaType.audio.rawValue,
        ]
        if let artwork { info[MPMediaItemPropertyArtwork] = artwork }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = info
        published = state
        publishedAt = Date()
    }

    private func add(_ command: MPRemoteCommand, _ make: @escaping (MPRemoteCommandEvent) -> Command?) {
        command.isEnabled = true
        let target = command.addTarget { [weak self] event in
            guard let action = make(event) else { return .commandFailed }
            Task { @MainActor in self?.handler?(action) }
            return .success
        }
        targets.append((command, target))
    }

    private func loadArtwork(_ url: URL?) {
        guard url != artworkURL else { return }
        artworkURL = url
        artwork = nil
        artworkTask?.cancel()
        guard let url else { return }
        artworkTask = Task { [weak self] in
            guard let (data, _) = try? await URLSession.shared.data(from: url),
                  let image = UIImage(data: data) else { return }
            guard let self, !Task.isCancelled, self.artworkURL == url else { return }
            let artwork = MPMediaItemArtwork(boundsSize: image.size) { _ in image }
            self.artwork = artwork
            if var info = MPNowPlayingInfoCenter.default().nowPlayingInfo {
                info[MPMediaItemPropertyArtwork] = artwork
                MPNowPlayingInfoCenter.default().nowPlayingInfo = info
            }
        }
    }

    private static func sameExceptPosition(_ a: PlaybackState, _ b: PlaybackState) -> Bool {
        var a = a
        a.position = b.position
        return a == b
    }
}
