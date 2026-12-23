import MusicCore
import SwiftUI

/// The same file inventory drives Your Library and Downloads. No catalogue request
/// is necessary to open a group, even for a downloaded YouTube Music playlist.
struct OfflineLists: View {
    @Environment(PlayerController.self) private var player
    @Environment(MusicService.self) private var music
    @Environment(LibraryStore.self) private var library
    var filter = ""
    var side: CGFloat? = nil

    var body: some View {
        let downloads = player.downloads
        let available = Set(downloads.songs.map(\.videoId))
        let repeatTracks = music.keepsOnRepeat ? music.phoneTracks(ofList: Mixes.onRepeatListId) ?? [] : []
        let groups = library.library.offlineGroups(downloads.songs, collections: downloads.keptLists.collections,
                                                   onRepeat: repeatTracks)
            .filter { filter.isEmpty || $0.title.localizedCaseInsensitiveContains(filter) }
        section("Partly downloaded", groups.filter { $0.completeList && !$0.complete(in: available) }, available)
        section("Ready offline", groups.filter { $0.complete(in: available) }, available)
        section("Saved tracks from lists", groups.filter { !$0.completeList && !$0.id.hasPrefix("tags:") }, available)
        section("Songs by album", groups.filter { $0.id.hasPrefix("tags:") }, available)
    }

    @ViewBuilder
    private func section(_ title: String, _ groups: [OfflineGroup], _ available: Set<String>) -> some View {
        if !groups.isEmpty {
            SectionHeader(title)
            if side != nil {
                LazyVGrid(columns: LibraryGrid.columns, spacing: 16) { entries(groups, available) }
            } else {
                entries(groups, available)
            }
        }
    }

    private func entries(_ groups: [OfflineGroup], _ available: Set<String>) -> some View {
        ForEach(groups) { group in
            let ready = group.ready(in: available)
            let song = player.downloads.song(ready.first)
            let count = group.completeList ? "\(ready.count) of \(group.ids.count) ready" : "\(ready.count) saved"
            NavigationLink(value: Route.offlineGroup(group)) {
                LibraryEntry(title: group.title, subtitle: (group.kind == .album ? "Album · " : "Playlist · ") + count, side: side) { size in
                    if group.id == LocalLibrary.likedListId {
                        LikedCover(size: size, corner: 5)
                    } else {
                        Artwork(url: song.flatMap { player.downloads.artworkURL(of: $0) ?? $0.artworkURL }, size: size, corner: 5)
                    }
                }
            }
            .buttonStyle(.plain)
        }
    }
}

struct OfflineGroupView: View {
    let group: OfflineGroup
    @Environment(MusicService.self) private var music
    @Environment(PlayerController.self) private var player
    @Environment(LibraryStore.self) private var library

    var body: some View {
        let downloads = player.downloads
        let byID = Dictionary(downloads.songs.map { ($0.videoId, $0) }, uniquingKeysWith: { first, _ in first })
        let ids = music.phoneTracks(ofList: group.id)?.compactMap(\.videoId)
            ?? downloads.keptLists.collections.first(where: { $0.id == group.id })?.ids ?? group.ids
        let tracks = ids.compactMap { byID[$0] }.map { downloads.item(of: $0) }
        let source = MediaItem(kind: group.kind, title: group.title, browseId: group.id)
        List {
            PageRows {
                if group.completeList {
                    Text("\(tracks.count) of \(ids.count) ready").foregroundStyle(.secondary)
                }
                if let id = source.phonePlaylistId, library.playlist(id) != nil {
                    NavigationLink("Open full playlist", value: Route.localPlaylist(id))
                } else if group.id == LocalLibrary.likedListId {
                    NavigationLink("Open Liked songs", value: Route.liked)
                } else if player.canStream, downloads.keptLists.collections.contains(where: { $0.id == group.id }) {
                    NavigationLink("Open full list", value: Route.collection(source))
                }
                HStack {
                    Button("Play", systemImage: "play.fill") { play(library.library.playable(tracks), source) }
                        .buttonStyle(.borderedProminent)
                    Button("Shuffle", systemImage: "shuffle") {
                        play(SpreadShuffle.shuffled(library.library.playable(tracks)), source, inOrder: false)
                    }
                    .buttonStyle(.bordered)
                }
                .disabled(tracks.isEmpty)
                ForEach(Array(tracks.enumerated()), id: \.offset) { index, track in
                    ItemRow(item: track, isCurrent: track.videoId == player.state.videoId, showsDuration: true) {
                        play(tracks, source, index: index)
                    }
                    .queueSwipes(track, music)
                }
            }
        }
        .listStyle(.plain)
        .navigationTitle(group.title)
    }

    private func play(_ tracks: [MediaItem], _ source: MediaItem, index: Int = 0, inOrder: Bool = true) {
        // Keep the phone source for private playlists, but always use saved files.
        music.play(list: tracks, startingAt: index, name: group.title,
                   source: source.browseId?.hasPrefix("phone:") == true ? source : nil,
                   savedFiles: true, inOrder: inOrder)
    }
}
