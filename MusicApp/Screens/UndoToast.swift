import SwiftUI

/// "Removed from liked songs · Undo" for a few seconds after a removal from the phone library
/// (unlike, out of a playlist, a deleted playlist), above the
/// mini player: white with dark text (Spotify's).
struct UndoToast: View {
    @Environment(LibraryStore.self) private var library

    @Environment(AppScreens.self) private var screens
    @Environment(SongActions.self) private var actions
#if DEBUG && targetEnvironment(simulator)
    /// Long enough for the slow screen test to reach it.
    static let seconds = 30
#else
    static let seconds = 6
#endif

    var body: some View {
        // The same way in and out as the app's other overlays: with a move and no animation to run
        // it, iOS showed the notice on the phone but let every tap through to what lay behind.
        ZStack {
            if let note = library.undoNote { notice(note).transition(.opacity) }
        }
        .animation(.easeOut(duration: 0.2), value: library.undoNote?.id)
    }

    private func notice(_ note: LibraryStore.UndoNote) -> some View {
        HStack(spacing: 18) {
            Text(note.message).font(.subheadline.weight(.medium)).foregroundStyle(.black).lineLimit(2)
            Spacer(minLength: 0)
            Group {
                if note.opensQueue && !screens.showQueue && !screens.showDockQueue {
                    Button("Open") {
                        library.dismissUndo(note.id)
                        screens.openQueue()
                    }
                    .accessibilityLabel("Open queue")
                }
                if let song = note.editSong {
                    Button("Edit") {
                        library.dismissUndo(note.id)
                        actions.saving = song
                    }
                    .accessibilityLabel("Edit playlists for \(song.title)")
                }
                if note.canUndo { Button("Undo") { library.undoLast() } }
            }
            .buttonStyle(.tap)
            .font(.subheadline.bold()).foregroundStyle(Color(red: 0.02, green: 0.46, blue: 0.37))
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        // On the card alone: around the whole notice, the letters cast one too.
        .background { RoundedRectangle(cornerRadius: 8).fill(.white).shadow(color: .black.opacity(0.3), radius: 8, y: 3) }
        // A tap beside the buttons stays here instead of playing the song behind.
        .background { Color.clear.contentShape(Rectangle()).onTapGesture {}.accessibilityHidden(true) }
        .padding(.horizontal, 12)
        .task(id: note.id) {
            AccessibilityNotification.Announcement(!note.canUndo ? note.message : "\(note.message). Undo available.").post()
            try? await Task.sleep(for: .seconds(Self.seconds))
            guard !Task.isCancelled else { return }
            library.dismissUndo(note.id)
        }
    }
}
