import Foundation
import MusicCore

extension SongSpeeds {
    private static let key = "songSpeeds"

    static func load() -> SongSpeeds {
        UserDefaults.standard.data(forKey: key).flatMap { try? JSONDecoder().decode(SongSpeeds.self, from: $0) } ?? SongSpeeds()
    }

    func save() {
        if let data = try? JSONEncoder().encode(self) { UserDefaults.standard.set(data, forKey: Self.key) }
    }
}

/// The speeds the player's menu offers; the one picked is kept until changed.
enum PlaybackSpeed {
    static let choices: [Double] = [0.75, 1, 1.25, 1.5, 2]
    static let key = "playbackSpeed"
    /// On: the pitch follows the speed ("sped up" and "slowed" sound); off keeps it.
    static let pitchKey = "playbackSpeedPitch"

    static var pitchFollows: Bool { UserDefaults.standard.bool(forKey: pitchKey) }

    /// The speed of songs without one of their own (`SongSpeeds`).
    static var usual: Double {
        let saved = UserDefaults.standard.double(forKey: key)
        return choices.contains(saved) ? saved : 1
    }

    /// "Normal", "1.5×".
    static func label(_ speed: Double) -> String {
        speed == 1 ? "Normal" : speed.formatted(.number.precision(.fractionLength(0...2))) + "×"
    }
}

/// Playback speed: the page's player (`speed.js`) and saved songs play at it. Plays, listens and
/// scrobbles still count by position, so a faster song counts as soon as it reaches the point.
extension PlayerController {
    func setSpeed(_ value: Double) {
        let chosen = PlaybackSpeed.choices.contains(value) ? value : 1
        if let videoId = state.videoId, hasOwnSpeed {
            songSpeeds.set(chosen, for: videoId)
            songSpeeds.save()
        } else {
            UserDefaults.standard.set(chosen, forKey: PlaybackSpeed.key)
        }
        use(speed: chosen)
        record("Speed: \(PlaybackSpeed.label(chosen))")
    }

    /// Whether the song playing keeps a speed of its own.
    var hasOwnSpeed: Bool { songSpeeds.speed(of: state.videoId) != nil }

    /// Only for this song: keeps the speed now for the song playing alone, or forgets it, back to
    /// the usual speed.
    func setOwnSpeed(_ on: Bool) {
        guard let videoId = state.videoId else { return }
        songSpeeds.set(on ? speed : nil, for: videoId)
        songSpeeds.save()
        if !on { use(speed: PlaybackSpeed.usual) }
        record(on ? "Speed: kept for this song" : "Speed: the usual one again")
    }

    /// A song starts: its own speed, or the usual one.
    func applySpeed(of videoId: String) {
        // Empty also when launch ran before the first unlock.
        if songSpeeds.isEmpty { songSpeeds = .load() }
        let wanted = songSpeeds.speed(of: videoId) ?? PlaybackSpeed.usual
        if wanted != speed { use(speed: wanted) } else if speed != 1 { sendSpeed() }
    }

    private func use(speed value: Double) {
        speed = value
        nowPlaying.speed = value
        saved.speed = value
        saved.applySpeed()
        sendSpeed()
    }

    /// Lets the pitch follow the speed (Deezer Remix Lab's sped-up and slowed sound) or keeps it.
    func setPitchFollows(_ on: Bool) {
        UserDefaults.standard.set(on, forKey: PlaybackSpeed.pitchKey)
        saved.applySpeed()
        sendSpeed()
        record(on ? "Speed: the pitch follows" : "Speed: the pitch is kept")
    }

    /// Tells the page the speed and pitch (each new song too: the player resets it).
    func sendSpeed() {
        let value = speed
        let keepPitch = !PlaybackSpeed.pitchFollows
        Task {
            _ = try? await webView.callAsyncJavaScript(
                "if (window.__musicApp && window.__musicApp.setSpeed) window.__musicApp.setSpeed(speed, keepPitch)",
                arguments: ["speed": value, "keepPitch": keepPitch], in: nil, contentWorld: .page)
        }
    }
}
