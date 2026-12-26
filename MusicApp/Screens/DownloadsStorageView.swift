import MusicCore
import SwiftUI

/// Downloads → Storage: the space downloads take, per downloaded list (Liked songs, phone
/// playlists, On repeat, albums and playlists) and the rest, the phone's free space, and removing downloads not
/// played in 90 days.
struct DownloadsStorageView: View {
    @Environment(MusicService.self) private var music
    @Environment(PlayerController.self) private var player
    @Environment(LibraryStore.self) private var library
    @State private var confirmTidy = false

    private var downloads: Downloads { player.downloads }

    private var unplayed: [SavedSong] {
        let cutoff = Date().addingTimeInterval(-Double(OfflineLibrary.unplayedDays) * 86_400)
        return downloads.library.unplayed(since: cutoff, keeping: player.state.videoId)
    }

    var body: some View {
        let lists = downloads.keptLists
        let saved = Set(downloads.songs.map(\.videoId))
        // An album or online playlist keeps its songs' IDs from when it was downloaded.
        let collections = lists.collections.filter { group in
            !lists.listIds.contains(group.id) && !group.ready(in: saved).isEmpty
        }
        let inLists = Set(lists.listIds.flatMap { lists.known[$0] ?? [] }).union(collections.flatMap(\.ids))
        let other = saved.subtracting(inLists)
        let stale = unplayed
        List {
            Section {
                LabeledContent("Downloads", value: "\(MusicService.songs(downloads.songs.count)) · \(DownloadsView.size(downloads.totalBytes))")
                if let free = Downloads.freeBytes {
                    LabeledContent("Free on this phone", value: DownloadsView.size(Int(free)))
                }
            }
            if !lists.listIds.isEmpty || !collections.isEmpty || !other.isEmpty {
                Section("By list") {
                    ForEach(lists.listIds, id: \.self) { listId in
                        usageRow(name(of: listId), downloads.library.usage(of: lists.known[listId] ?? []))
                    }
                    ForEach(collections) { group in
                        usageRow(group.title, downloads.library.usage(of: Set(group.ids)))
                    }
                    if !other.isEmpty {
                        usageRow("Other downloads", downloads.library.usage(of: other))
                    }
                }
            }
            Section {
                if stale.isEmpty {
                    Text("Nothing to remove: every download was saved or played in the last \(OfflineLibrary.unplayedDays) days.")
                        .foregroundStyle(.secondary)
                } else {
                    let bytes = stale.reduce(0) { $0 + $1.bytes }
                    Button("Remove \(stale.count) not played in \(OfflineLibrary.unplayedDays) days (\(DownloadsView.size(bytes)))", role: .destructive) {
                        confirmTidy = true
                    }
                    .confirmationDialog("Remove \(stale.count) downloads not played in \(OfflineLibrary.unplayedDays) days?",
                                        isPresented: $confirmTidy, titleVisibility: .visible) {
                        Button("Remove \(stale.count) downloads", role: .destructive) {
                            music.removeDownloads(stale.map { downloads.item(of: $0) })
                        }
                    }
                }
            } header: {
                Text("Tidy up")
            } footer: {
                Text("They stay in your playlists and liked songs and can be downloaded again. Downloaded lists do not download them again.")
            }
        }
        .navigationTitle("Storage")
    }

    private func usageRow(_ name: String, _ usage: (songs: Int, bytes: Int)) -> some View {
        LabeledContent(name, value: "\(usage.songs) song\(usage.songs == 1 ? "" : "s") · \(DownloadsView.size(usage.bytes))")
    }

    /// A downloaded list's name: Liked songs, On repeat or the phone playlist's own.
    private func name(of listId: String) -> String {
        if listId == LocalLibrary.likedListId { return "Liked songs" }
        if listId == Mixes.onRepeatListId { return "On repeat" }
        if let id = MediaItem(kind: .playlist, title: "", browseId: listId).phonePlaylistId, let playlist = library.playlist(id) {
            return playlist.name
        }
        return "A deleted playlist"
    }
}
