import Foundation

/// The speeds the player's menu offers; the one picked is kept until changed.
enum PlaybackSpeed {
    static let choices: [Double] = [0.75, 1, 1.25, 1.5, 2]
    static let key = "playbackSpeed"

    static var current: Double {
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
        UserDefaults.standard.set(chosen, forKey: PlaybackSpeed.key)
        speed = chosen
        saved.applySpeed()
        sendSpeed()
        record("Speed: \(PlaybackSpeed.label(chosen))")
    }

    /// Tells the page the speed (each new song too: the player resets it).
    func sendSpeed() {
        let value = speed
        Task {
            _ = try? await webView.callAsyncJavaScript(
                "if (window.__musicApp && window.__musicApp.setSpeed) window.__musicApp.setSpeed(speed)",
                arguments: ["speed": value], in: nil, contentWorld: .page)
        }
    }
}
