import SwiftUI

/// "Removed from liked songs · Undo" for a few seconds after a removal from the phone library
/// (unlike, out of a playlist, a deleted playlist), above the mini player.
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
        if let note = library.undoNote {
            HStack(spacing: 12) {
                Text(note.message).font(.subheadline).lineLimit(2)
                Spacer(minLength: 0)
                if note.opensQueue && !screens.showQueue && !screens.showDockQueue {
                    Button("Open") {
                        library.dismissUndo(note.id)
                        screens.openQueue()
                    }
                    .accessibilityLabel("Open queue")
                    .font(.subheadline.bold()).foregroundStyle(Color.appAccent)
                }
                if let song = note.editSong {
                    Button("Edit") {
                        library.dismissUndo(note.id)
                        actions.saving = song
                    }
                    .accessibilityLabel("Edit playlists for \(song.title)")
                    .font(.subheadline.bold()).foregroundStyle(Color.appAccent)
                }
                if note.canUndo {
                    Button("Undo") { library.undoLast() }
                        .font(.subheadline.bold())
                        .foregroundStyle(Color.appAccent)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(Color.surfaceRaised, in: RoundedRectangle(cornerRadius: 12))
            .padding(.horizontal, 12)
            .transition(.move(edge: .bottom).combined(with: .opacity))
            .id(note.id)
            .task(id: note.id) {
                try? await Task.sleep(for: .seconds(Self.seconds))
                guard !Task.isCancelled else { return }
                withAnimation { library.dismissUndo(note.id) }
            }
            .onAppear {
                AccessibilityNotification.Announcement(!note.canUndo ? note.message : "\(note.message). Undo available.").post()
            }
        }
    }
}
