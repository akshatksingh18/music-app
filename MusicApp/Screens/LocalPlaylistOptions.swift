import MusicCore
import SwiftUI

/// A phone playlist's chips and the choices under its ⋯.
extension LocalPlaylistView {
    /// Spotify's chips under the buttons: Add, Edit, Sort, Name & details; then what narrows the
    /// list, downloaded songs and artists.
    func actionChips(_ playlist: LocalPlaylist) -> some View {
        SideShelf(spacing: 8, showing: artist) {
            Button { addingSongs = true } label: { ActionChip(title: "Add", icon: "plus") }
                .buttonStyle(.tap)
                .accessibilityLabel("Add songs")
            if !playlist.items.isEmpty {
                Button {
                    showingMissing = false
                    withAnimation { editMode = .active }
                } label: { ActionChip(title: "Edit", icon: "line.3.horizontal") }
                    .buttonStyle(.tap)
                OptionsButton("Sort and filter") {
                    ChoiceRows(all: Order.allCases, picked: $order) { $0.rawValue }
                    Toggle("Downloaded only", systemImage: "arrow.down.circle", isOn: $downloadedOnly)
                } label: {
                    ActionChip(title: order == .custom ? "Sort" : order.rawValue, icon: "arrow.up.arrow.down")
                }
                .accessibilityLabel("Sort and filter")
            }
            OptionsButton(OptionHead(playlist, detail: "Name & details")) {
                naming(playlist)
            } label: { ActionChip(title: "Name & details", icon: "pencil") }
            if downloadedOnly {
                FilterChip(title: "Downloaded", picked: true, clears: true) { downloadedOnly = false }
            }
            ArtistChipItems(names: LocalLibrary.artistChips(for: playlist.items), picked: $artist)
        }
        .padding(.bottom, 8)
    }

    @ViewBuilder
    func naming(_ playlist: LocalPlaylist) -> some View {
        Button("Rename", systemImage: "pencil") {
            newName = playlist.name
            renaming = true
        }
        Button(playlist.about == nil ? "Add description" : "Edit description", systemImage: "text.alignleft") {
            newAbout = playlist.about ?? ""
            editingAbout = true
        }
        Button("Choose cover photo", systemImage: "photo") { pickingCover = true }
        if playlist.cover != nil {
            Button("Remove cover photo", systemImage: "photo.badge.minus") { library.setCover(nil, ofPlaylist: id) }
        }
    }

    @ViewBuilder
    func menu(_ playlist: LocalPlaylist) -> some View {
        Section { naming(playlist) }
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
            OptionMenu("Combine with", systemImage: "arrow.triangle.merge") {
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
        ShareLink(item: LocalLibrary.shareText(name: playlist.name, about: playlist.about, items: playlist.items, notes: playlist.notes)) {
            Label("Share song list", systemImage: "square.and.arrow.up")
        }
        .optionShare()
        Button("Share as picture", systemImage: "photo") { screens.open(.songCard(.phoneList(playlist))) }
        ShareLink(item: CSVFile(name: playlist.name, content: .songs(playlist.items)), preview: SharePreview(playlist.name + ".csv")) {
            Label("Export as CSV", systemImage: "tablecells")
        }
        .optionShare()
        let copies = library.duplicateCount(inPlaylist: id)
        if copies > 0 {
            Button("Remove \(copies) duplicate\(copies == 1 ? "" : "s")", systemImage: "square.on.square.dashed") {
                library.removeDuplicates(inPlaylist: id)
            }
        }
        Button("Delete playlist", systemImage: "trash", role: .destructive) { confirmingDelete = true }
    }
}
