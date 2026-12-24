import MusicCore
import PhotosUI
import UIKit
import SwiftUI

/// A playlist on the phone: play, shuffle, find, sort, reorder, remove, rename, pin, duplicate,
/// delete.
struct LocalPlaylistView: View {
    enum Order: String, CaseIterable { case custom = "Your order", title = "Title", artist = "Artist", plays = "Most played", played = "Recently played" }

    let id: UUID
    @Environment(MusicService.self) private var music
    @Environment(LibraryStore.self) private var library
    @Environment(PlayerController.self) private var player
    @Environment(AppScreens.self) private var screens
    @Environment(\.dismiss) private var dismiss
    @State private var renaming = false
    @State private var confirmingDelete = false
    @State private var newName = ""
    @State private var editingAbout = false
    @State private var newAbout = ""
    /// The song whose note is being written, and the text.
    @State private var noting: String?
    @State private var newNote = ""
    @State private var filter = ""
    @State private var order: Order = .custom
    @State private var downloadedOnly = false
    /// An artist chip picked: only their songs show.
    @State private var artist: String?
    @State private var showingMissing = false
    @State private var suggestions: [MediaItem] = []
    @State private var suggestionsNote: String?
    @State private var loadingSuggestions = false
    @State private var added = 0
    @State private var editMode: EditMode = .inactive
    /// Songs picked while editing (their IDs), for the actions bar.
    @State private var selection = Set<String>()
    @State private var pickingCover = false
    @State private var coverPick: PhotosPickerItem?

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
            List(selection: $selection) {
                PageRows {
                    HStack(spacing: 14) {
                        PlaylistCover(items: playlist.items, cover: playlist.cover, size: 96)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(playlist.name).font(.title3.bold()).lineLimit(2)
                            Text(playlist.items.lengthSummary).font(.footnote).foregroundStyle(.secondary)
                            if playlist.playsPrivate {
                                Label("Plays kept private", systemImage: "eye.slash").font(.footnote).foregroundStyle(.secondary)
                            }
                            if playlist.collectsLikes {
                                Label("Songs you like go here too", systemImage: "heart").font(.footnote).foregroundStyle(.secondary)
                            }
                        }
                    }
                    .listRowSeparator(.hidden)
                    if let about = playlist.about {
                        Text(about).font(.subheadline).foregroundStyle(.secondary)
                            .listRowSeparator(.hidden)
                            .onTapGesture { newAbout = about; editingAbout = true }
                            .accessibilityAddTraits(.isButton)
                            .accessibilityHint("Edits the description")
                    }
                    PlayShuffleButtons(list: shown, name: playlist.name, source: .phoneList(playlist))
                        .listRowSeparator(.hidden)
                    PlaylistAvailability(tracks: playlist.items, downloadedOnly: $downloadedOnly, showingMissing: $showingMissing)
                        .listRowSeparator(.hidden)
                    if !showingMissing { songRows(playlist, shown: shown, editable: editable) }
                }
            }
            .listStyle(.plain)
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
            .navigationTitle(playlist.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(editMode.isEditing ? "Done" : "Edit") {
                        showingMissing = false
                        withAnimation { editMode = editMode.isEditing ? .inactive : .active }
                    }
                    .fontWeight(editMode.isEditing ? .bold : .regular)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Menu("More", systemImage: "ellipsis.circle") {
                        Button("Rename", systemImage: "pencil") {
                            newName = playlist.name
                            renaming = true
                        }
                        Button(playlist.about == nil ? "Add description" : "Edit description", systemImage: "text.alignleft") {
                            newAbout = playlist.about ?? ""
                            editingAbout = true
                        }
                        Button("Insights", systemImage: "chart.bar") { screens.open(.playlistInsights(id)) }
                            .disabled(playlist.items.isEmpty)
                        Button("Start playlist radio", systemImage: "dot.radiowaves.left.and.right") {
                            // A private playlist's name stays out of the plays' record.
                            music.startRadio(from: playlist.items, name: playlist.playsPrivate ? "Playlist radio" : "\(playlist.name) radio")
                        }
                        .disabled(playlist.items.isEmpty || !player.canStream)
                        Button(playlist.pinned ? "Unpin" : "Pin to top of Library", systemImage: playlist.pinned ? "pin.slash" : "pin") {
                            library.togglePin(id)
                        }
                        Button("Duplicate", systemImage: "plus.square.on.square") {
                            if let copy = library.duplicatePlaylist(id) { screens.open(.localPlaylist(copy)) }
                        }
                        let others = library.library.orderedPlaylists.filter { $0.id != id }
                        if !others.isEmpty {
                            Menu("Combine with", systemImage: "arrow.triangle.merge") {
                                ForEach(others) { other in
                                    Button(other.name) {
                                        if let combined = library.combinePlaylists(id, with: other.id) { screens.open(.localPlaylist(combined)) }
                                    }
                                }
                            }
                        }
                        Toggle(isOn: Binding(get: { playlist.addsToTop }, set: { library.setAddsToTop($0, ofPlaylist: id) })) {
                            Label("Add new songs at the top", systemImage: "arrow.up.to.line")
                        }
                        Toggle(isOn: Binding(get: { playlist.playsPrivate }, set: { library.setPlaysPrivate($0, ofPlaylist: id) })) {
                            Label("Keep plays private", systemImage: "eye.slash")
                        }
                        Toggle(isOn: Binding(get: { playlist.collectsLikes }, set: { library.setCollectsLikes($0, ofPlaylist: id) })) {
                            Label("Add songs I like here too", systemImage: "heart.text.square")
                        }
                        Button("Choose cover photo", systemImage: "photo") { pickingCover = true }
                        if playlist.cover != nil {
                            Button("Remove cover photo", systemImage: "photo.badge.minus") { library.setCover(nil, ofPlaylist: id) }
                        }
                        ShareLink(item: LocalLibrary.shareText(name: playlist.name, about: playlist.about, items: playlist.items, notes: playlist.notes)) {
                            Label("Share song list", systemImage: "square.and.arrow.up")
                        }
                        ShareLink(item: CSVFile(name: playlist.name, content: .songs(playlist.items)), preview: SharePreview(playlist.name + ".csv")) {
                            Label("Export as CSV", systemImage: "tablecells")
                        }
                        let copies = library.duplicateCount(inPlaylist: id)
                        if copies > 0 {
                            Button("Remove \(copies) duplicate\(copies == 1 ? "" : "s")", systemImage: "square.on.square.dashed") {
                                library.removeDuplicates(inPlaylist: id)
                            }
                        }
                        Button("Delete playlist", systemImage: "trash", role: .destructive) { confirmingDelete = true }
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

    @ViewBuilder
    private func songRows(_ playlist: LocalPlaylist, shown: [MediaItem], editable: Bool) -> some View {
        if playlist.items.count > 8 || !filter.isEmpty || order != .custom {
            HStack(spacing: 8) {
                FindField(prompt: "Find in playlist", text: $filter)
                Menu {
                    Picker("Sort", selection: $order) {
                        ForEach(Order.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                    Toggle("Downloaded only", systemImage: "arrow.down.circle", isOn: $downloadedOnly)
                } label: {
                    Image(systemName: "arrow.up.arrow.down").frame(width: 36, height: 36)
                        .accessibilityLabel("Sort and filter")
                }
            }
            .listRowSeparator(.hidden)
        }
        ArtistChips(names: LocalLibrary.artistChips(for: playlist.items), picked: $artist)
            .listRowSeparator(.hidden)
        ForEach(Array(shown.enumerated()), id: \.element.id) { index, item in
            ItemRow(item: item, isCurrent: item.videoId == player.state.videoId, showsDuration: true,
                    note: item.videoId.flatMap { playlist.notes[$0] }) {
                // While editing, a tap picks the row; the row's button keeps it from the list.
                if editMode.isEditing {
                    selection.formSymmetricDifference([item.id])
                } else {
                    music.play(list: shown, startingAt: index, name: playlist.name, source: .phoneList(playlist))
                }
            }
            .tag(item.id)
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
            Text("Choose Add to playlist from a song’s menu.").foregroundStyle(.secondary)
        } else if shown.isEmpty {
            Text(downloadedOnly && filter.isEmpty && artist == nil ? "No songs downloaded yet." : "No songs match.")
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private func suggestionsSection(_ playlist: LocalPlaylist) -> some View {
        Section {
            if loadingSuggestions, suggestions.isEmpty {
                ProgressView().frame(maxWidth: .infinity).listRowSeparator(.hidden)
            } else if let suggestionsNote, suggestions.isEmpty {
                Text(suggestionsNote).font(.footnote).foregroundStyle(.secondary).listRowSeparator(.hidden)
            }
            ForEach(suggestions) { item in
                HStack(spacing: 0) {
                    ItemRow(item: item, isCurrent: item.videoId == player.state.videoId) {
                        music.play(item, from: "Suggested for \(playlist.name)")
                    }
                    Button("Add to \(playlist.name)", systemImage: "plus.circle") {
                        library.add(item, toPlaylist: id)
                        suggestions.removeAll { $0.videoId == item.videoId }
                        added += 1
                    }
                    .labelStyle(.iconOnly)
                    .font(.title2)
                    .foregroundStyle(Color.appAccent)
                    .buttonStyle(.tap)
                    .frame(width: 44, height: 44)
                }
                .contextMenu { ItemActions(item: item) }
            }
        } header: {
            HStack {
                Text("Suggested songs").font(.headline).foregroundStyle(.primary)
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
                           move: movable ? { toTop in library.movePicked(offsets, inPlaylist: id, toTop: toTop) } : nil) {
            library.removeItems(at: offsets, fromPlaylist: id)
            selection = []
        }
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

/// A playlist's cover: four different artworks in a square, or the first one.
struct PlaylistCover: View {
    let items: [MediaItem]
    /// The playlist's own photo, shown instead of the artworks.
    var cover: Data?
    let size: CGFloat
    var corner: CGFloat = 6

    /// Decoded covers, so lists do not decode the JPEG on every redraw.
    private static let decoded = NSCache<NSNumber, UIImage>()

    var body: some View {
        if let cover, let image = Self.image(cover) {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
                .frame(width: size, height: size)
                .clipShape(RoundedRectangle(cornerRadius: corner))
                .accessibilityHidden(true)
        } else {
            artworks
        }
    }

    private static func image(_ data: Data) -> UIImage? {
        let key = NSNumber(value: data.hashValue)
        if let image = decoded.object(forKey: key) { return image }
        guard let image = UIImage(data: data) else { return nil }
        decoded.setObject(image, forKey: key)
        return image
    }

    @ViewBuilder
    private var artworks: some View {
        var seen = Set<URL>()
        let art = Array(items.compactMap(\.thumbnail).filter { seen.insert($0).inserted }.prefix(4))
        if art.count == 4 {
            let half = size / 2
            VStack(spacing: 0) {
                HStack(spacing: 0) {
                    Artwork(url: art[0], size: half, corner: 0)
                    Artwork(url: art[1], size: half, corner: 0)
                }
                HStack(spacing: 0) {
                    Artwork(url: art[2], size: half, corner: 0)
                    Artwork(url: art[3], size: half, corner: 0)
                }
            }
            .frame(width: size, height: size)
            .clipShape(RoundedRectangle(cornerRadius: corner))
        } else {
            Artwork(url: art.first, size: size, corner: corner)
        }
    }
}
