import MusicCore
import SwiftUI

/// Repeat a part, in the player's options: marks its start; the chip under the controls ends it.
struct RepeatPartOption: View {
    @Environment(PlayerController.self) private var player

    var body: some View {
        if player.part != nil {
            Button("Stop repeating the part", systemImage: "repeat") { player.clearPart() }
        } else if player.state.duration > 0, !player.state.adShowing {
            Button("Repeat a part from \(formatTime(player.state.position))", systemImage: "repeat") { player.startPart() }
        }
    }
}

/// Under the player's controls while a part is marked: a tap ends it here, then the cross turns
/// it off.
struct RepeatPartChip: View {
    @Environment(PlayerController.self) private var player
    @Environment(LibraryStore.self) private var library

    var body: some View {
        if let part = player.part {
            HStack(spacing: 0) {
                if let end = part.end {
                    label("Repeating \(formatTime(part.start)) – \(formatTime(end))")
                } else {
                    Button {
                        if !player.endPart() { library.notify("Play on a little before ending the part") }
                    } label: {
                        label("Part starts at \(formatTime(part.start)) · Tap to end it here")
                    }
                }
                Button("Stop repeating the part", systemImage: "xmark") { player.clearPart() }
                    .labelStyle(.iconOnly)
                    .font(.caption.bold())
                    .frame(width: 36, height: 32)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.tap)
            .background(Color.white.opacity(0.12), in: Capsule())
            .padding(.top, 10)
        }
    }

    private func label(_ text: String) -> some View {
        Label(text, systemImage: "repeat")
            .font(.caption.weight(.semibold).monospacedDigit())
            .lineLimit(1)
            .padding(.leading, 12)
            .frame(minHeight: 32)
            .contentShape(Rectangle())
    }
}
