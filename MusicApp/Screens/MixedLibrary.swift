import MusicCore
import SwiftUI

/// One feed of music. The individual filters retain their own sorts and menus.
struct MixedLibrary: View {
    let side: CGFloat?
    let byName: Bool
    let account: [MediaItem]
    @Environment(LibraryStore.self) private var store
    @Environment(AppScreens.self) private var screens
    @Environment(MusicService.self) private var music

    private var items: [MediaItem] {
        let library = store.library
        var seen = Set(library.pins.map { $0.browseId ?? $0.id })
        let rank = Dictionary(library.recentLists.enumerated().map { ($0.element.browseId ?? $0.element.id, $0.offset) },
                              uniquingKeysWith: min)
        let phone = library.orderedPlaylists(by: .updated).filter { $0.folder == nil || $0.pinned }
        let pinned = Set(phone.filter(\.pinned).map { LocalLibrary.phoneListId($0.id) })
        let entries = phone.map { MediaItem.phoneList($0) } + library.saved + library.followed + account
        let unique = entries.filter { seen.insert($0.browseId ?? $0.id).inserted }
        return unique.sorted { a, b in
            let first = a.browseId ?? a.id, second = b.browseId ?? b.id
            if pinned.contains(first) != pinned.contains(second) { return pinned.contains(first) }
            if byName { return a.title.localizedStandardCompare(b.title) == .orderedAscending }
            return (rank[first] ?? .max) < (rank[second] ?? .max)
        }
    }

    var body: some View {
        if side != nil {
            LazyVGrid(columns: LibraryGrid.columns, alignment: .leading, spacing: 18) { entries }
        } else {
            entries
        }
    }

    @ViewBuilder private var entries: some View {
        ForEach(items, id: \.browseIdOrID) { item in
            if let id = item.phonePlaylistId, let playlist = store.playlist(id) {
                PhonePlaylistRow(playlist: playlist, side: side)
            } else {
                Button { screens.openOrPlay(item, music) } label: {
                    LibraryEntry(title: item.title, subtitle: description(item), side: side, centered: item.kind == .artist) {
                        Artwork(url: LibraryGrid.cover(item, $0), size: $0, corner: 5, circle: item.kind == .artist)
                    }
                }
                .buttonStyle(.tap)
                .holdOptions(OptionHead(item)) {
                    ItemActions(item: item)
                    if store.isSaved(item) {
                        Button("Remove from Library", systemImage: "minus.circle") { store.toggleSaved(item) }
                    }
                    if item.kind == .artist, store.isFollowing(item.browseId) {
                        Button("Unfollow", systemImage: "minus.circle") { store.toggleFollow(item) }
                    }
                }
            }
        }
        ForEach(store.library.folders, id: \.self) { folder in
            FolderRow(name: folder, count: store.library.playlists.filter { $0.folder == folder }.count, side: side)
        }
        ForEach(store.library.smartPlaylists) { list in
            SmartPlaylistRow(smart: list, side: side)
                .holdOptions(OptionHead(list.name, detail: "Smart playlist")) {
                    Button("Play", systemImage: "play.fill") { music.playLocalPlaylist(list.id, shuffled: false) }
                    Button("Shuffle", systemImage: "shuffle") { music.playLocalPlaylist(list.id, shuffled: true) }
                }
        }
    }

    private func description(_ item: MediaItem) -> String {
        let detail = item.artist.isEmpty ? item.subtitle : item.artist
        return [item.kind.rawValue.capitalized, detail].filter { !$0.isEmpty }.joined(separator: " · ")
    }
}

private extension MediaItem {
    var browseIdOrID: String { browseId ?? id }
}
