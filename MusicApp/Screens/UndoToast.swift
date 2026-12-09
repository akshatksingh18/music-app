import SwiftUI

/// "Removed from liked songs · Undo" for a few seconds after a removal from the phone library
/// (unlike, out of a playlist, a deleted playlist), above the mini player.
struct UndoToast: View {
    @Environment(LibraryStore.self) private var library

    static let seconds = 6

    var body: some View {
        if let note = library.undoNote {
            HStack(spacing: 12) {
                Text(note.message).font(.subheadline).lineLimit(2)
                Spacer(minLength: 0)
                if note.change != nil {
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
                withAnimation { library.dismissUndo(note.id) }
            }
            .onAppear {
                AccessibilityNotification.Announcement(note.change == nil ? note.message : "\(note.message). Undo available.").post()
            }
        }
    }
}
