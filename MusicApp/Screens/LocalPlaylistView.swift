import MusicCore
import PhotosUI
import UIKit
import SwiftUI

/// A playlist on the phone: play, shuffle, find, sort, reorder, remove, rename, pin, duplicate,
/// delete.
struct LocalPlaylistView: View {
    enum Order: String, CaseIterable { case custom = "Your order", title = "Title", artist = "Artist", plays = "Most played" }

    let id: UUID
    @Environment(MusicService.self) private var music
    @Environment(LibraryStore.self) private var library
    @Environment(PlayerController.self) private var player
    @Environment(AppScreens.self) private var screens
    @Environment(\.dismiss) private var dismiss
    @State private var renaming = false
    @State private var confirmingDelete = false
    @State private var newName = ""
    @State private var filter = ""
    @State private var order: Order = .custom
    @State private var downloadedOnly = false
    @State private var suggestions: [MediaItem] = []
    @State private var suggestionsNote: String?
    @State private var loadingSuggestions = false
    @State private var added = 0
    @State private var editMode: EditMode = .inactive
    /// Songs picked while editing (their IDs), for the actions bar.
    @State private var selection = Set<String>()
    @State private var pickingCover = false
    @State private var coverPick: PhotosPickerItem?

    var body: some View {
        if let playlist = library.playlist(id) {
            let shown = arranged(playlist.items)
            let editable = order == .custom && filter.trimmingCharacters(in: .whitespaces).isEmpty && !downloadedOnly
            List(selection: $selection) {
                HStack(spacing: 14) {
                    PlaylistCover(items: playlist.items, cover: playlist.cover, size: 96)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(playlist.name).font(.title3.bold()).lineLimit(2)
                        Text(summary(playlist.items)).font(.footnote).foregroundStyle(.secondary)
                    }
                }
                .listRowSeparator(.hidden)
                PlayShuffleButtons(list: shown, name: playlist.name, source: .phoneList(playlist))
                    .listRowSeparator(.hidden)
                if playlist.items.count > 8 {
                    HStack(spacing: 8) {
                        HStack(spacing: 6) {
                            Image(systemName: "magnifyingglass").foregroundStyle(.secondary).accessibilityHidden(true)
                            TextField("Find in playlist", text: $filter).autocorrectionDisabled()
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .background(Color.surfaceRaised, in: RoundedRectangle(cornerRadius: 8))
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
                ForEach(Array(shown.enumerated()), id: \.element.id) { index, item in
                    ItemRow(item: item, isCurrent: item.videoId == player.state.videoId, showsDuration: true) {
                        // While editing, a tap picks the row (the list's own selection).
                        if !editMode.isEditing {
                            music.play(list: shown, startingAt: index, name: playlist.name, source: .phoneList(playlist))
                        }
                    }
                    .tag(item.id)
                    .opacity(library.isBlocked(item) ? 0.45 : 1)
                    .queueSwipes(item, music)
                }
                // Removing and moving use the saved order, so they work only while it is shown whole.
                .onDelete(perform: editable ? { (offsets: IndexSet) in library.removeItems(at: offsets, fromPlaylist: id) } : nil)
                .onMove(perform: editable ? { (source: IndexSet, destination: Int) in
                    library.moveItems(from: source, to: destination, inPlaylist: id)
                } : nil)
                if editable, !playlist.items.isEmpty {
                    suggestionsSection(playlist)
                }
            }
            .listStyle(.plain)
            .environment(\.editMode, $editMode)
            .safeAreaInset(edge: .top) {
                if editMode.isEditing { selectionBar(playlist) }
            }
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
            .overlay {
                if playlist.items.isEmpty {
                    Text("Add songs from any song's menu: Add to playlist.").foregroundStyle(.secondary).padding()
                } else if shown.isEmpty {
                    Text("No songs match.").foregroundStyle(.secondary).padding()
                }
            }
            .navigationTitle(playlist.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(editMode.isEditing ? "Done" : "Edit") {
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
                        Button("Choose cover photo", systemImage: "photo") { pickingCover = true }
                        if playlist.cover != nil {
                            Button("Remove cover photo", systemImage: "photo.badge.minus") { library.setCover(nil, ofPlaylist: id) }
                        }
                        ShareLink(item: LocalLibrary.shareText(name: playlist.name, items: playlist.items)) {
                            Label("Share song list", systemImage: "square.and.arrow.up")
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
            .confirmationDialog("Delete \(playlist.name)?", isPresented: $confirmingDelete, titleVisibility: .visible) {
                Button("Delete playlist", role: .destructive) {
                    library.deletePlaylist(id)
                    dismiss()
                }
            } message: {
                Text("Its \(playlist.items.count) songs stay in your liked songs and history. A library backup can bring it back.")
            }
        } else {
            Text("This playlist was deleted.").foregroundStyle(.secondary)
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
                    .buttonStyle(.plain)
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
        let query = filter.trimmingCharacters(in: .whitespaces)
        var found = query.isEmpty ? items : items.filter {
            $0.title.localizedCaseInsensitiveContains(query) || $0.artist.localizedCaseInsensitiveContains(query)
                || $0.album.localizedCaseInsensitiveContains(query)
        }
        if downloadedOnly { found = found.filter { player.downloads.contains($0.videoId) } }
        switch order {
        case .custom: return found
        case .plays: return library.library.mostPlayedFirst(found)
        case .title: return found.sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
        case .artist:
            return found.sorted {
                let byArtist = $0.artist.localizedCaseInsensitiveCompare($1.artist)
                return byArtist == .orderedSame ? $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending : byArtist == .orderedAscending
            }
        }
    }

    /// While editing: pick songs (tap or the circles), then queue them, add them to another
    /// playlist or remove them (with Undo).
    private func selectionBar(_ playlist: LocalPlaylist) -> some View {
        let picked = playlist.items.filter { selection.contains($0.id) }
        return HStack(spacing: 18) {
            Text(picked.isEmpty ? "Pick songs" : "\(picked.count) picked")
                .font(.subheadline.bold())
            Spacer()
            Group {
                Button("Play next", systemImage: "text.line.first.and.arrowtriangle.forward") {
                    music.queue(songs: picked, name: playlist.name, next: true)
                }
                Button("Add to queue", systemImage: "text.append") {
                    music.queue(songs: picked, name: playlist.name, next: false)
                }
                Menu("Add to playlist", systemImage: "text.badge.plus") {
                    ForEach(library.library.orderedPlaylists.filter { $0.id != id }) { other in
                        Button(other.name) {
                            let added = library.add(picked, toPlaylist: other.id)
                            library.notify("Added \(MusicService.songs(added)) to \(other.name)")
                        }
                    }
                }
                Button("Remove", systemImage: "trash", role: .destructive) {
                    let offsets = IndexSet(playlist.items.indices.filter { selection.contains(playlist.items[$0].id) })
                    library.removeItems(at: offsets, fromPlaylist: id)
                    selection = []
                }
            }
            .labelStyle(.iconOnly)
            .disabled(picked.isEmpty)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(.bar)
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

    private func summary(_ items: [MediaItem]) -> String {
        let seconds = items.reduce(0) { $0 + ($1.duration ?? 0) }
        let minutes = Int((seconds / 60).rounded())
        let length = minutes >= 60 ? "\(minutes / 60) h \(minutes % 60) min" : "\(minutes) min"
        return "\(items.count) songs · \(length)"
    }
}

/// A playlist's cover: four different artworks in a square, or the first one.
struct PlaylistCover: View {
    let items: [MediaItem]
    /// The playlist's own photo, shown instead of the artworks.
    var cover: Data?
    let size: CGFloat

    /// Decoded covers, so lists do not decode the JPEG on every redraw.
    private static let decoded = NSCache<NSNumber, UIImage>()

    var body: some View {
        if let cover, let image = Self.image(cover) {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
                .frame(width: size, height: size)
                .clipShape(RoundedRectangle(cornerRadius: size > 60 ? 10 : 6))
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
            .clipShape(RoundedRectangle(cornerRadius: size > 60 ? 10 : 6))
        } else {
            Artwork(url: art.first, size: size, corner: size > 60 ? 10 : 6)
        }
    }
}
