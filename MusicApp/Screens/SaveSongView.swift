import MusicCore
import SwiftUI

/// Presented from the navigation stack, the player, Related or the queue. Each
/// presentation layer owns its own sheet so a menu can close before saving.
@MainActor
@Observable
final class SongActions {
    var saving: MediaItem?
    var options: MediaItem?
    var credits: MediaItem?
}

@MainActor
private struct SongSheets: ViewModifier {
    @State private var actions = SongActions()

    func body(content: Content) -> some View {
        content
            .environment(actions)
            .sheet(item: $actions.saving) { item in SaveSongView(item: item) }
            .sheet(item: $actions.credits) { item in SongCreditsView(item: item) }
            .sheet(item: $actions.options) { item in
                SongOptions(item: item) { EmptyView() }.environment(actions)
            }
    }
}

extension View {
    @MainActor func songSheets() -> some View { modifier(SongSheets()) }
}

struct SaveSongView: View {
    let item: MediaItem
    @Environment(LibraryStore.self) private var library
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        MembershipForm(item: item, initial: SongMembership(item, in: library.library)) {
            dismiss()
        }
    }
}

private struct MembershipForm: View {
    let item: MediaItem
    let close: () -> Void
    @Environment(LibraryStore.self) private var library
    @AppStorage(LibraryStore.likeAddsKey) private var likeAdds = false
    @State private var original: SongMembership
    @State private var draft: SongMembership
    @State private var creating = false
    @State private var name = ""
    @State private var filter = ""

    init(item: MediaItem, initial: SongMembership, close: @escaping () -> Void) {
        self.item = item
        self.close = close
        _original = State(initialValue: initial)
        _draft = State(initialValue: initial)
    }

    private var lists: [LocalPlaylist] {
        library.library.playlists.filter { filter.isEmpty || $0.name.localizedCaseInsensitiveContains(filter) }
            .sorted { $0.updated > $1.updated }
    }

    var body: some View {
        NavigationStack {
            List {
                HStack {
                    Artwork(url: item.thumbnail, size: 52, corner: 5)
                    VStack(alignment: .leading) {
                        Text(item.title).font(.headline)
                        Text(item.artist).font(.subheadline).foregroundStyle(.secondary)
                    }
                }
                if creating {
                    HStack {
                        TextField("New playlist name", text: $name)
                        Button("Cancel new playlist", systemImage: "xmark.circle") { creating = false; name = "" }
                            .labelStyle(.iconOnly).buttonStyle(.tap)
                    }
                } else {
                    Button("New playlist", systemImage: "plus") { creating = true }
                }
                Button { draft.liked.toggle() } label: {
                    HStack {
                        LikedCover(size: 48, corner: 5)
                        Text("Liked songs")
                        Spacer()
                        check(draft.liked)
                    }
                }
                .accessibilityValue(draft.liked ? "Selected" : "Not selected")
                if likeAdds {
                    Text("Songs added to playlists are also liked.").font(.footnote).foregroundStyle(.secondary)
                }
                if library.library.playlists.count > 8 {
                    FindField(prompt: "Find a playlist", text: $filter)
                }
                ForEach(lists) { list in
                    let selected = draft.playlists.contains(list.id)
                    Button {
                        if selected { draft.playlists.remove(list.id) } else { draft.playlists.insert(list.id) }
                    } label: {
                        HStack {
                            PlaylistCover(items: list.items, cover: list.cover, size: 48)
                            VStack(alignment: .leading) {
                                Text(list.name).lineLimit(2)
                                Text(list.playsPrivate ? "Private plays" : list.folder ?? "Playlist")
                                    .font(.footnote).foregroundStyle(.secondary)
                            }
                            Spacer()
                            check(selected)
                        }
                    }
                    .accessibilityValue(selected ? "Selected" : "Not selected")
                }
            }
            .listStyle(.plain)
            .tint(.primary)
            .navigationTitle("Save to")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel", action: close) }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        library.commitSong(item, from: original, to: draft, name: name, likeAdds: likeAdds)
                        close()
                    }
                    .disabled(creating && name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }

    private func check(_ selected: Bool) -> some View {
        Image(systemName: selected ? "checkmark.circle.fill" : "circle")
            .font(.title2).foregroundStyle(selected ? Color.appAccent : Color.secondary)
            .accessibilityHidden(true)
    }
}

extension LibraryStore {
    func saveToLikes(_ item: MediaItem) {
        let original = SongMembership(item, in: library)
        var draft = original
        draft.liked = true
        commitSong(item, from: original, to: draft, offerEdit: true)
    }

    func commitSong(_ item: MediaItem, from original: SongMembership, to draft: SongMembership,
                    name: String = "", likeAdds: Bool = false, offerEdit: Bool = false) {
        guard draft != original || !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        let edit = update { $0.applyMembership(item, from: original, to: draft, newName: name,
                                               likeAdds: likeAdds, at: Date()) }
        guard let edit else { return }
        let saved = SongMembership(item, in: library)
        let count = saved.playlists.count
        let message = count > 0 ? "Saved in \(count) playlist\(count == 1 ? "" : "s")" +
            (saved.liked ? " and Liked songs" : "") : (saved.liked ? "Saved to Liked songs" : "Removed from your lists")
        notify(message, editSong: offerEdit ? item : nil) { [weak self] in
            self?.update { $0.undoMembership(edit, at: Date()) }
        }
    }
}
