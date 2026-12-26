import MusicCore
import SwiftUI

/// Pin to Library or Unpin, for an album, playlist or artist (up to 20 pins, as Spotify allows).
struct PinButton: View {
    let item: MediaItem
    @Environment(LibraryStore.self) private var library

    var body: some View {
        if library.library.isPinned(item) {
            Button("Unpin from Library", systemImage: "pin.slash") { library.togglePinned(item) }
        } else if library.library.canPin {
            Button("Pin to Library", systemImage: "pin") { library.togglePinned(item) }
        }
    }
}

/// The pinned albums, playlists and artists: a row of cards at the top of Library; a long press
/// opens Edit pins to reorder or unpin them.
struct PinnedRow: View {
    @Environment(LibraryStore.self) private var library
    @Environment(MusicService.self) private var music
    @Environment(AppScreens.self) private var screens
    @State private var editing = false

    var body: some View {
        let pins = library.library.pins
        if !pins.isEmpty {
            SideShelf {
                ForEach(pins) { item in
                    Button { screens.openOrPlay(item, music) } label: {
                        VStack(alignment: item.kind == .artist ? .center : .leading, spacing: 6) {
                            Artwork(url: item.thumbnail, size: 96, corner: 6, circle: item.kind == .artist)
                            PlayingTitle(item).font(.caption).lineLimit(1)
                        }
                        .frame(width: 96)
                    }
                    .buttonStyle(.tap)
                    .holdOptions(OptionHead(item)) {
                        ItemActions(item: item)
                        Button("Edit pins", systemImage: "pin.circle") { editing = true }
                    }
                    .accessibilityLabel("\(item.title), pinned")
                    .accessibilityAction(named: "Edit pins") { editing = true }
                }
            }
            .padding(.bottom, 12)
            .sheet(isPresented: $editing) {
                EditOrderView(title: "Edit pins", items: { library.library.pins },
                              move: { library.movePins(from: $0, to: $1) }, remove: { library.unpin(at: $0) }) {
                    "\($0) of \(LocalLibrary.pinLimit) pins. Drag to reorder; delete to unpin."
                }
            }
        }
    }
}

/// Edit pins (the cards at the top of Library) and Edit Speed dial: drag to reorder, or delete.
struct EditOrderView: View {
    let title: String
    /// Read here, so the list follows each change.
    let items: () -> [MediaItem]
    let move: (IndexSet, Int) -> Void
    let remove: (IndexSet) -> Void
    /// The line under the list, for how many there are.
    let note: (Int) -> String
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(items()) { item in
                        HStack(spacing: 12) {
                            Artwork(url: item.thumbnail, size: 44, corner: 6, circle: item.kind == .artist)
                            Text(item.title).lineLimit(1)
                        }
                    }
                    .onMove(perform: move)
                    .onDelete(perform: remove)
                } footer: {
                    Text(note(items().count))
                }
            }
            .environment(\.editMode, .constant(.active))
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() }.fontWeight(.bold) }
            .onChange(of: items().isEmpty) { _, empty in if empty { dismiss() } }
        }
    }
}

/// A phone playlist in Library or a folder; a long press plays, shuffles, pins, files it in a
/// folder or duplicates it.
struct PhonePlaylistRow: View {
    let playlist: LocalPlaylist
    /// Set in Library's grid view: a tile with a cover this wide.
    var side: CGFloat? = nil
    @Environment(LibraryStore.self) private var library
    @Environment(MusicService.self) private var music
    @State private var naming = false
    @State private var folderName = ""

    @Environment(PlayerController.self) private var player
    /// A row says more than a tile has room for.
    private var subtitle: String {
        let ready = Set(playlist.items.compactMap(\.videoId)).intersection(player.downloads.songs.map(\.videoId)).count
        let songs = ready > 0 ? "\(ready) of \(playlist.items.count) downloaded" : MusicService.songs(playlist.items.count)
        guard side == nil else { return songs }
        return "Playlist • " + songs + (playlist.playsPrivate ? " • private plays" : "")
    }

    var body: some View {
        NavigationLink(value: Route.localPlaylist(playlist.id)) {
            LibraryEntry(title: playlist.name, subtitle: subtitle, side: side, pinned: playlist.pinned, source: PlaySource(list: .phoneList(playlist))) {
                PlaylistCover(items: playlist.items, cover: playlist.cover, size: $0)
            }
        }
        .buttonStyle(.plain)
        .holdOptions(OptionHead(playlist, detail: MusicService.songs(playlist.items.count))) {
            Button("Play", systemImage: "play.fill") { music.playLocalPlaylist(playlist.id, shuffled: false) }
            Button("Shuffle", systemImage: "shuffle") { music.playLocalPlaylist(playlist.id, shuffled: true) }
            Button(playlist.pinned ? "Unpin" : "Pin to top", systemImage: playlist.pinned ? "pin.slash" : "pin") {
                library.togglePin(playlist.id)
            }
            OptionMenu("Move to folder", systemImage: "folder") {
                ForEach(library.library.folders.filter { $0 != playlist.folder }, id: \.self) { name in
                    Button(name) { library.move(playlist: playlist.id, toFolder: name) }
                }
                Button("New folder", systemImage: "folder.badge.plus") {
                    folderName = ""
                    naming = true
                }
                if playlist.folder != nil {
                    Button("Take out of folder", systemImage: "folder.badge.minus") { library.move(playlist: playlist.id, toFolder: nil) }
                }
            }
            Button("Duplicate", systemImage: "plus.square.on.square") { library.duplicatePlaylist(playlist.id) }
        }
        .alert("New folder", isPresented: $naming) {
            TextField("Name", text: $folderName)
            Button("Cancel", role: .cancel) {}
            Button("Create") { library.move(playlist: playlist.id, toFolder: folderName) }
        } message: {
            Text("\(playlist.name) goes into it.")
        }
    }
}

/// A Library folder row: its name and how many playlists it holds.
struct FolderRow: View {
    let name: String
    let count: Int
    var side: CGFloat? = nil
    @Environment(MusicService.self) private var music

    var body: some View {
        NavigationLink(value: Route.folder(name)) {
            LibraryEntry(title: name, subtitle: "Folder • \(count) playlist\(count == 1 ? "" : "s")", side: side) {
                IconTile(systemName: "folder.fill", tint: .appAccent, size: $0)
            }
        }
        .buttonStyle(.plain)
        // Pocket Casts' folder menus: play the folder's songs without opening it.
        .holdOptions(OptionHead(name, detail: "Folder")) {
            Button("Play", systemImage: "play.fill") { music.playFolder(name, shuffled: false) }
            Button("Shuffle", systemImage: "shuffle") { music.playFolder(name, shuffled: true) }
        }
    }
}

/// The playlists in one folder, with Play, Shuffle and Download for all their songs; rename or
/// remove the folder (its playlists stay).
struct PlaylistFolderView: View {
    @Environment(LibraryStore.self) private var library
    @Environment(\.dismiss) private var dismiss
    @AppStorage("playlistOrder") private var playlistOrder: PlaylistOrder = .custom
    @State private var name: String
    @State private var renaming = false
    @State private var newName = ""

    init(name: String) {
        _name = State(initialValue: name)
    }

    var body: some View {
        let playlists = library.library.orderedPlaylists(by: playlistOrder).filter { $0.folder == name }
        let songs = library.library.songs(inFolder: name)
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                if !songs.isEmpty {
                    PlayShuffleButtons(list: songs, name: name) { folderOptions }.padding(.vertical, 12)
                }
                ForEach(playlists) { PhonePlaylistRow(playlist: $0) }
            }
            .padding(.horizontal, 16)
        }
        .overlay {
            if playlists.isEmpty { Text("No playlists in this folder.").foregroundStyle(.secondary) }
        }
        .navigationTitle(name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                // With songs, the buttons above them have these.
                if songs.isEmpty {
                    OptionsButton(name) { folderOptions } label: { Image(systemName: "ellipsis") }
                        .accessibilityLabel("More").tint(.white)
                }
            }
        }
        .alert("Rename folder", isPresented: $renaming) {
            TextField("Name", text: $newName)
            Button("Cancel", role: .cancel) {}
            Button("Rename") {
                let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !trimmed.isEmpty else { return }
                library.renameFolder(name, to: trimmed)
                name = trimmed
            }
        } message: {
            Text("Removing a folder keeps its playlists in Library.")
        }
    }

    @ViewBuilder
    private var folderOptions: some View {
        Button("Rename", systemImage: "pencil") {
            newName = name
            renaming = true
        }
        Button("Remove folder", systemImage: "folder.badge.minus", role: .destructive) {
            library.removeFolder(name)
            dismiss()
        }
    }
}

/// One search over the phone's library: songs (liked, playlists, downloads, played lately),
/// phone playlists and folders, saved and pinned lists, and artists followed.
struct LibrarySearchView: View {
    @Environment(LibraryStore.self) private var library
    @Environment(MusicService.self) private var music
    @Environment(PlayerController.self) private var player
    @Environment(AppScreens.self) private var screens
    @State private var query = ""
    @State private var lyrics: [LyricsSearch.Song] = []

    var body: some View {
        let results = library.library.search(query, downloads: player.downloads.items)
        let sung = LyricsSearch.find(query, in: lyrics)
        List {
            PageRows {
                if !results.playlists.isEmpty {
                    Section("Your playlists") {
                        ForEach(results.playlists) { playlist in
                            NavigationLink(value: Route.localPlaylist(playlist.id)) {
                                LibraryRow(title: playlist.name, subtitle: (playlist.folder.map { "In \($0) · " } ?? "") + "\(MusicService.songs(playlist.items.count))", source: PlaySource(list: .phoneList(playlist))) {
                                    PlaylistCover(items: playlist.items, cover: playlist.cover, size: 48)
                                }
                            }
                        }
                    }
                }
                if !results.smartPlaylists.isEmpty {
                    Section("Smart playlists") {
                        ForEach(results.smartPlaylists) { smart in
                            SmartPlaylistRow(smart: smart)
                        }
                    }
                }
                if !results.lists.isEmpty {
                    Section("Albums, playlists and artists") {
                        ForEach(results.lists) { item in
                            ItemRow(item: item) { screens.openOrPlay(item, music) }
                        }
                    }
                }
                if !results.songs.isEmpty {
                    Section("Songs") {
                        ForEach(results.songs) { item in
                            ItemRow(item: item, showsDuration: true) { music.play(item) }
                                .queueSwipes(item, music)
                        }
                    }
                }
                if !sung.isEmpty {
                    Section("In the lyrics") {
                        ForEach(sung) { found in
                            ItemRow(item: found.item, note: "“\(found.line)”") { music.play(found.item) }
                                .queueSwipes(found.item, music)
                        }
                    }
                }
            }
        }
        .listStyle(.plain)
        .task { lyrics = await music.lyricsOnPhone() }
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Songs, playlists, albums, artists")
        .overlay {
            if query.trimmingCharacters(in: .whitespaces).isEmpty {
                ContentUnavailableView("Search your library", systemImage: "magnifyingglass",
                                       description: Text("Liked songs, playlists and folders, downloads and words from their lyrics, saved albums and artists you follow."))
            } else if results.isEmpty, sung.isEmpty {
                ContentUnavailableView.search(text: query)
            }
        }
        .navigationTitle("Search Library")
        .navigationBarTitleDisplayMode(.inline)
    }
}
