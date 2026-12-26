import MusicCore
import SwiftUI

/// The player's Previous and Next: a tap changes the song; held, the bar winds back or forward
/// through it (Apple Music's), faster after two seconds, and the song plays on from there when
/// let go. One seek at the end, so the page is not asked for ten a second.
struct HoldToWindButton: View {
    let title: String
    let icon: String
    let forward: Bool
    /// The song's length; nil while it cannot be wound (an ad, nothing playing), when holding is a tap.
    let length: Double?
    @Binding var place: Double?
    let tap: () -> Void
    @Environment(PlayerController.self) private var player
    @State private var winding: Task<Void, Never>?
    @State private var held = false

    var body: some View {
        Button(title, systemImage: icon) {
            // Letting go can reach here before or after the press ends; the seek is sent once either way.
            end()
            if held { held = false } else { tap() }
        }
            .buttonStyle(PressStyle { pressed in if pressed { begin() } else { end() } })
            .sensoryFeedback(.impact, trigger: held) { _, now in now }
            .onDisappear { end() }
    }

    private func begin() {
        held = false
        winding?.cancel()
        winding = Task {
            try? await Task.sleep(for: .milliseconds(450))
            guard !Task.isCancelled, let length else { return }
            held = true
            let song = player.state.videoId
            var now = player.position(at: Date())
            var steps = 0
            while !Task.isCancelled {
                guard player.state.videoId == song else {
                    place = nil
                    return
                }
                let step = steps < 20 ? 1.0 : 3.0
                now = min(max(now + (forward ? step : -step), 0), max(length - 1, 0))
                place = now
                steps += 1
                try? await Task.sleep(for: .milliseconds(100))
            }
        }
    }

    private func end() {
        guard let running = winding else { return }
        running.cancel()
        winding = nil
        guard held, let place else { return }
        player.control(.seek(place))
        self.place = nil
    }
}

/// The app's plain button, telling when a finger is down on it.
private struct PressStyle: ButtonStyle {
    let changed: (Bool) -> Void

    func makeBody(configuration: Configuration) -> some View {
        TapButtonStyle().makeBody(configuration: configuration)
            .onChange(of: configuration.isPressed) { _, pressed in changed(pressed) }
    }
}
