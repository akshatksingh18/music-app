import MusicCore
import PhotosUI
import UIKit
import SwiftUI

/// A playlist on the phone: play, shuffle, find, sort, reorder, remove, rename, pin, duplicate,
/// delete.
struct LocalPlaylistView: View {
    enum Order: String, CaseIterable { case custom = "Your order", title = "Title", artist = "Artist", plays = "Most played", played = "Recently played" }

    let id: UUID
    @Environment(MusicService.self) var music
    @Environment(LibraryStore.self) var library
    @Environment(PlayerController.self) var player
    @Environment(AppScreens.self) var screens
    @Environment(\.dismiss) private var dismiss
    @State var renaming = false
    @State var confirmingDelete = false
    @State var newName = ""
    @State var editingAbout = false
    @State var newAbout = ""
    /// The song whose note is being written, and the text.
    @State private var noting: String?
    @State private var newNote = ""
    @State private var filter = ""
    /// Kept for each playlist.
    @AppStorage var order: Order
    @State var downloadedOnly = false
    /// An artist chip picked: only their songs show.
    @State var artist: String?
    @State var showingMissing = false
    @State private var suggestions: [MediaItem] = []
    @State private var suggestionsNote: String?
    @State private var loadingSuggestions = false
    @State private var added = 0
    @State var editMode: EditMode = .inactive
    /// Songs picked while editing (their IDs), for the actions bar.
    @State private var selection = Set<String>()
    @State var addingSongs = false
    @State var pickingCover = false
    @State private var coverPick: PhotosPickerItem?
    @State private var scrolled = false

    init(id: UUID) {
        self.id = id
        _order = AppStorage(wrappedValue: .custom, "sort.\(id.uuidString)")
    }

    /// The Note swipe for a song: opens its note to write or change.
    private func noteAction(_ item: MediaItem, in playlist: LocalPlaylist) -> (() -> Void)? {
        guard let videoId = item.videoId else { return nil }
        return {
            newNote = playlist.notes[videoId] ?? ""
            noting = videoId
        }
    }

    var body: some View {
        if let playlist = library.playlist(id) {
            let shown = arranged(playlist.items)
            let editable = order == .custom && filter.trimmingCharacters(in: .whitespaces).isEmpty && !downloadedOnly && artist == nil
            ScrollViewReader { proxy in
            List(selection: $selection) {
                PageRows {
                    if findable(playlist) {
                        FindField(prompt: "Find in playlist", text: $filter).fadesUnderBar().padding(.bottom, 8)
                    }
                    ListPageHeader(title: playlist.name) {
                        PlaylistCover(items: playlist.items, cover: playlist.cover, size: 238, corner: 4)
                    } lines: {
                        Text(playlist.items.lengthSummary)
                        if playlist.playsPrivate { Label("Plays kept private", systemImage: "eye.slash") }
                        if playlist.collectsLikes { Label("Songs you like go here too", systemImage: "heart") }
                    }
                    .modifier(HiddenFind(proxy: proxy, hides: findable(playlist)))
                    if let about = playlist.about {
                        Text(about).font(.subheadline).foregroundStyle(.secondary)
                            .onTapGesture { newAbout = about; editingAbout = true }
                            .accessibilityAddTraits(.isButton)
                            .accessibilityHint("Edits the description")
                    }
                    PlayShuffleButtons(list: shown, name: playlist.name, source: .phoneList(playlist)) { menu(playlist) }
                    if !editMode.isEditing { actionChips(playlist) }
                    PlaylistAvailability(tracks: playlist.items, showingMissing: $showingMissing)
                    if !showingMissing { songRows(playlist, shown: shown, editable: editable) }
                }
            }
            .listStyle(.plain)
            .jumpsToPlaying(editMode.isEditing || showingMissing ? nil : shown.first { music.isNow($0) }?.id)
            }
            .environment(\.editMode, $editMode)
            .safeAreaInset(edge: .top) {
                if editMode.isEditing { selectionBar(playlist, movable: editable) }
            }
            .onChange(of: downloadedOnly) { _, _ in selection = [] }
            .onChange(of: filter) { _, _ in selection = [] }
            .onChange(of: artist) { _, _ in selection = [] }
            .onChange(of: editMode.isEditing) { _, editing in if !editing { selection = [] } }
            // A photo from the library (no permission needed), cropped square and kept small.
            .photosPicker(isPresented: $pickingCover, selection: $coverPick, matching: .images)
            .onChange(of: coverPick) { _, pick in
                guard let pick else { return }
                Task {
                    if let data = try? await pick.loadTransferable(type: Data.self), let cover = Self.coverJPEG(data) {
                        library.setCover(cover, ofPlaylist: id)
                    }
                    coverPick = nil
                }
            }
            .task(id: playlist.items.isEmpty) {
                if suggestions.isEmpty, !playlist.items.isEmpty { await loadSuggestions(playlist) }
            }
            .artworkTint(playlist.items.first?.artwork(size: 600))
            .listTitleBar(playlist.name, after: ListPageHeader<EmptyView, EmptyView>.end + (findable(playlist) ? 48 : 0), scrolled: $scrolled,
                          keepsBar: editMode.isEditing, source: PlaySource(name: playlist.name, list: .phoneList(playlist)),
                          play: editMode.isEditing || shown.isEmpty ? nil : {
                              music.play(list: library.library.playable(shown), startingAt: 0, name: playlist.name, source: .phoneList(playlist))
                          })
            .toolbar {
                if editMode.isEditing {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Done") { withAnimation { editMode = .inactive } }.fontWeight(.bold)
                    }
                }
            }
            .alert("Rename playlist", isPresented: $renaming) {
                TextField("Name", text: $newName)
                Button("Cancel", role: .cancel) {}
                Button("Save") { library.renamePlaylist(id, to: newName) }
            }
            .alert("Playlist description", isPresented: $editingAbout) {
                TextField("Description", text: $newAbout, axis: .vertical)
                Button("Cancel", role: .cancel) {}
                Button("Save") { library.setAbout(newAbout, ofPlaylist: id) }
            } message: {
                Text("Shown under the name and in Share song list. Leave it empty to remove it.")
            }
            .sheet(isPresented: $addingSongs) { AddSongsView(playlistId: id) }
            .alert("Song note", isPresented: Binding(get: { noting != nil }, set: { if !$0 { noting = nil } })) {
                TextField("Note", text: $newNote, axis: .vertical)
                Button("Cancel", role: .cancel) {}
                Button("Save") { if let noting { library.setNote(newNote, forSong: noting, inPlaylist: id) } }
            } message: {
                Text("Shown under the song and in Share song list. Leave it empty to remove it.")
            }
            .confirmationDialog("Delete \(playlist.name)?", isPresented: $confirmingDelete, titleVisibility: .visible) {
                Button("Delete playlist", role: .destructive) {
                    library.deletePlaylist(id)
                    dismiss()
                }
            } message: {
                Text("Its \(playlist.items.count) songs stay in your liked songs and history. Library → Recently deleted keeps it for 30 days.")
            }
        } else {
            Text("This playlist was deleted.").foregroundStyle(.secondary)
        }
    }

    /// Longer lists get a find field, over the cover until pulled down.
    private func findable(_ playlist: LocalPlaylist) -> Bool { playlist.items.count > 8 || !filter.isEmpty }

    @ViewBuilder
    private func songRows(_ playlist: LocalPlaylist, shown: [MediaItem], editable: Bool) -> some View {
        ForEach(Array(shown.enumerated()), id: \.element.id) { index, item in
            ItemRow(item: item, note: item.videoId.flatMap { playlist.notes[$0] }) {
                // While editing, a tap picks the row; the row's button keeps it from the list.
                if editMode.isEditing {
                    selection.formSymmetricDifference([item.id])
                } else {
                    music.play(list: shown, startingAt: index, name: playlist.name, source: .phoneList(playlist))
                }
            }
            .tag(item.id)
            .tracksInView(item.id)
            .opacity(library.isBlocked(item) ? 0.45 : 1)
            .queueSwipes(item, music, note: noteAction(item, in: playlist))
        }
        // Removing and moving use the saved order, so they work only while it is shown whole.
        .onDelete(perform: editable ? { (offsets: IndexSet) in library.removeItems(at: offsets, fromPlaylist: id) } : nil)
        .onMove(perform: editable ? { (source: IndexSet, destination: Int) in
            library.moveItems(from: source, to: destination, inPlaylist: id)
        } : nil)
        if editable, !playlist.items.isEmpty {
            suggestionsSection(playlist)
        }
        if playlist.items.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text("Add songs here, or choose Add to playlist from a song’s menu.").foregroundStyle(.secondary)
                Button("Add songs") { addingSongs = true }.mainButton()
            }
            .padding(.vertical, 12)
        } else if shown.isEmpty {
            Text(downloadedOnly && filter.isEmpty && artist == nil ? "No songs downloaded yet." : "No songs match.")
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private func suggestionsSection(_ playlist: LocalPlaylist) -> some View {
        Section {
            if loadingSuggestions, suggestions.isEmpty {
                ProgressView().frame(maxWidth: .infinity)
            } else if let suggestionsNote, suggestions.isEmpty {
                Text(suggestionsNote).font(.footnote).foregroundStyle(.secondary)
            }
            ForEach(suggestions) { item in
                HStack(spacing: 0) {
                    ItemRow(item: item) {
                        music.play(item, from: "Suggested for \(playlist.name)")
                    }
                    Button("Add to \(playlist.name)", systemImage: "plus.circle") {
                        library.add(item, toPlaylist: id)
                        suggestions.removeAll { $0.videoId == item.videoId }
                        added += 1
                    }
                    .labelStyle(.iconOnly)
                    .font(.title2)
                    .foregroundStyle(Color.secondary)
                    .buttonStyle(.tap)
                    .frame(width: 44, height: 44)
                }
            }
        } header: {
            HStack {
                Text("Recommended songs").font(.title3.bold()).foregroundStyle(.white)
                Spacer()
                Button("Refresh", systemImage: "arrow.clockwise") { Task { await loadSuggestions(playlist) } }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.tap)
                    .foregroundStyle(Color.appAccent)
                    .disabled(loadingSuggestions)
            }
            .padding(.top, 16)
        } footer: {
            Text("From YouTube Music's radios for songs in this playlist.").font(.caption).foregroundStyle(.secondary)
        }
        .sensoryFeedback(.success, trigger: added)
    }

    private func loadSuggestions(_ playlist: LocalPlaylist) async {
        loadingSuggestions = true
        defer { loadingSuggestions = false }
        do {
            suggestions = try await music.playlistSuggestions(for: playlist)
            suggestionsNote = suggestions.isEmpty ? "No suggestions for this playlist yet." : nil
        } catch {
            suggestionsNote = "Suggestions did not load: \(PlayerController.describe(error))"
        }
    }

    private func arranged(_ items: [MediaItem]) -> [MediaItem] {
        var found = (artist.map { LocalLibrary.songs(in: items, byArtist: $0) } ?? items).matching(filter)
        if downloadedOnly { found = found.filter { player.downloads.contains($0.videoId) } }
        switch order {
        case .custom: return found
        case .plays: return library.library.mostPlayedFirst(found)
        case .played: return library.library.recentlyPlayedFirst(found)
        case .title: return found.sortedByTitle()
        case .artist: return found.sortedByArtist()
        }
    }

    /// While editing: pick songs (tap or the circles), then queue them, move them to the top or
    /// bottom (in the playlist's own order, shown whole), add them to another playlist or remove
    /// them (with Undo).
    private func selectionBar(_ playlist: LocalPlaylist, movable: Bool) -> some View {
        let offsets = IndexSet(playlist.items.indices.filter { selection.contains(playlist.items[$0].id) })
        return SongPickBar(picked: playlist.items.filter { selection.contains($0.id) }, name: playlist.name,
                           playlistId: id, removeLabel: "Remove",
                           move: movable ? { toTop in library.movePicked(offsets, inPlaylist: id, toTop: toTop) } : nil, remove: {
            library.removeItems(at: offsets, fromPlaylist: id)
            selection = []
        })
    }

    /// A photo cropped to a 600-pixel square JPEG.
    static func coverJPEG(_ data: Data) -> Data? {
        guard let image = UIImage(data: data) else { return nil }
        let side: CGFloat = 600
        let scale = max(side / image.size.width, side / image.size.height)
        let drawn = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let square = UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { _ in
            image.draw(in: CGRect(x: (side - drawn.width) / 2, y: (side - drawn.height) / 2, width: drawn.width, height: drawn.height))
        }
        return square.jpegData(compressionQuality: 0.8)
    }

}
