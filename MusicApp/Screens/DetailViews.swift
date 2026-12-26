import MusicCore
import SwiftUI

/// An album or playlist from YouTube Music: artwork, title, Play and Shuffle, its tracks, and
/// the shelves YouTube Music puts under them.
struct CollectionView: View {
    enum Order: String, CaseIterable { case own = "Playlist order", title = "Title", artist = "Artist", album = "Album" }

    let item: MediaItem
    @Environment(MusicService.self) private var music
    @Environment(PlayerController.self) private var player
    @Environment(AppScreens.self) private var screens
    @Environment(LibraryStore.self) private var library
    @State private var page: CollectionPage?
    @State private var problem: String?
    @State private var find = ""
    /// A playlist's sort, kept for it: its songs show and play this way.
    @AppStorage private var order: Order
    /// Select songs: rows pick instead of playing, for the actions bar.
    @State private var picking = false
    @State private var picked = Set<String>()
    @State private var scrolled = false
    @ScaledMetric(relativeTo: .title2) private var titleSize: CGFloat = 24

    /// Lists this long get a find field.
    private static let findFrom = 15

    init(item: MediaItem) {
        self.item = item
        _order = AppStorage(wrappedValue: .own, "sort.\(item.browseId ?? "")")
    }

    var body: some View {
        ScrollViewReader { proxy in
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                if let page = sorted {
                    let findable = page.tracks.count >= Self.findFrom
                    if findable {
                        FindField(prompt: "Find in \(page.kind == .album ? "album" : "playlist")", text: $find)
                            .fadesUnderBar()
                            .padding(.vertical, 8)
                    }
                    header(page).modifier(HiddenFind(proxy: proxy, hides: findable))
                    // Tapping a found song plays the whole list from it (its place in the list kept).
                    let shown = Array(page.tracks.enumerated()).filter { $0.element.matches(find) }
                    ForEach(shown, id: \.offset) { index, track in
                        TrackRow(
                            track: track, inAlbum: page.kind == .album, picked: picking ? picked.contains(track.id) : nil
                        ) {
                            if picking {
                                picked.formSymmetricDifference([track.id])
                            } else {
                                music.play(track: index, of: page, browseId: item.browseId)
                            }
                        }
                        .tracksInView(index)
                    }
                    if page.tracks.isEmpty {
                        Text("This list has no songs to show.").foregroundStyle(.secondary).padding(.vertical, 30)
                    } else if shown.isEmpty {
                        Text("No songs match.").foregroundStyle(.secondary).padding(.vertical, 20)
                    }
                    ForEach(page.more) { ShelfView(shelf: $0) }
                } else if let problem {
                    LoadProblem(message: problem) { Task { await load() } }
                } else {
                    ProgressView().frame(maxWidth: .infinity).padding(.vertical, 80)
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .jumpsToPlaying(picking ? nil : sorted.flatMap { page in
            page.tracks.firstIndex { music.isNow($0) && $0.matches(find) }
        })
        }
        .safeAreaInset(edge: .top) {
            if picking, let page { SongPickBar(picked: pickedSongs(page), name: page.title, done: { endPicking() }) }
        }
        .artworkTint(page.flatMap { MediaItem(kind: .album, title: "", thumbnail: $0.thumbnail).artwork(size: 600) })
        .listTitleBar(page?.title ?? item.title, after: (page?.tracks.count ?? 0) >= Self.findFrom ? 350 : 300, scrolled: $scrolled, keepsBar: picking, source: page.map(source), play: picking ? nil : sorted.map { page in
            return { music.play(track: 0, of: page, browseId: item.browseId) }
        })
        .task { if page == nil { await load() } }
    }

    /// The page with its songs in the order picked. YouTube Music would play its own order, so a
    /// sorted list plays from the phone.
    private var sorted: CollectionPage? {
        guard var page, order != .own else { return page }
        switch order {
        case .own: break
        case .title: page.tracks = page.tracks.sortedByTitle()
        case .artist: page.tracks = page.tracks.sortedByArtist()
        case .album: page.tracks = page.tracks.sortedBy(\.album)
        }
        page.playsOwnTracks = true
        return page
    }

    private func endPicking() {
        picking = false
        picked = []
    }

    /// The songs picked, in the order shown, with the album's name and cover on an album's.
    private func pickedSongs(_ page: CollectionPage) -> [MediaItem] {
        var chosen = sorted ?? page
        chosen.tracks = chosen.tracks.filter { picked.contains($0.id) }
        return music.downloadTracks(of: chosen)
    }

    private func source(_ page: CollectionPage) -> PlaySource {
        PlaySource(name: page.title, list: item.browseId.map { page.listItem(browseId: $0) })
    }

    /// The list as one item, for its menu.
    private var playable: MediaItem {
        var list = item
        if let page {
            list.playlistId = page.playlistId ?? list.playlistId
            list.thumbnail = page.thumbnail ?? list.thumbnail
        }
        return list
    }

    /// Spotify's list header: big centred artwork, the title and artist on the left, then a peek
    /// at the cover, save, download and more on the left, shuffle and a big play button on the right.
    private func header(_ page: CollectionPage) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Artwork(url: MediaItem(kind: .album, title: "", thumbnail: page.thumbnail).artwork(size: 600), size: 248, corner: 4)
                .shadow(color: .black.opacity(0.5), radius: 20, y: 12)
                .frame(maxWidth: .infinity)
                .padding(.bottom, 14)
            Text(page.title).font(.system(size: titleSize, weight: .bold)).multilineTextAlignment(.leading)
            if !page.artist.isEmpty {
                if let artistId = page.artistId {
                    ArtistLine(name: page.artist, browseId: artistId)
                } else {
                    Text(page.artist).font(.footnote.bold())
                }
            }
            let plays = page.kind == .album ? library.library.plays(ofAlbum: page.title, artist: page.artist, id: item.browseId) : 0
            Text([page.subtitle, page.detail, plays > 0 ? "you played it \(plays)×" : ""].filter { !$0.isEmpty }.joined(separator: " • "))
                .font(.footnote).foregroundStyle(.secondary)
            HStack(spacing: 18) {
                PeekCover(url: page.thumbnail)
                if let browseId = item.browseId {
                    let entry = page.listItem(browseId: browseId)
                    let saved = library.isSaved(entry)
                    Button(saved ? "Remove from Library" : "Save to Library", systemImage: saved ? "checkmark.circle.fill" : "plus.circle") {
                        library.toggleSaved(entry)
                    }
                    .labelStyle(.iconOnly)
                    .font(.title2)
                    .foregroundStyle(saved ? Color.appAccent : Color.secondary)
                    .buttonStyle(.tap)
                    .sensoryFeedback(.selection, trigger: saved)
                }
                DownloadButton(tracks: music.downloadTracks(of: page), collection: item.browseId.map {
                    OfflineGroup(id: $0, title: page.title, kind: page.kind,
                                 ids: page.tracks.compactMap(\.videoId), completeList: page.continuation == nil)
                })
                OptionsButton(OptionHead(playable)) {
                    Button(picking ? "Done selecting" : "Select songs", systemImage: "checkmark.circle") {
                        if picking { endPicking() } else { picking = true }
                    }
                    ItemActions(item: playable)
                } label: { MoreLabel() }.accessibilityLabel("More")
                Spacer()
                ShuffleButton {
                    music.shuffle(list: page.tracks, name: page.title, source: item.browseId.map { page.listItem(browseId: $0) })
                }
                PlayCircleButton(source: source(page)) { music.play(track: 0, of: page, browseId: item.browseId) }
            }
            .disabled(page.tracks.isEmpty)
            .padding(.top, 4)
            if page.kind != .album, page.tracks.count >= Self.findFrom || order != .own {
                OptionsButton("Sort") {
                    ChoiceRows(all: Order.allCases, picked: $order) { $0.rawValue }
                } label: {
                    ActionChip(title: order == .own ? "Sort" : order.rawValue, icon: "arrow.up.arrow.down")
                }
                .accessibilityLabel("Sort songs")
                .padding(.top, 6)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 8)
        .padding(.bottom, 10)
    }

    private func load() async {
        guard let browseId = item.browseId else {
            problem = "This list has no page on YouTube Music."
            return
        }
        do {
            var loaded = try await music.collection(browseId)
            page = loaded
            problem = nil
            // A long playlist's other tracks follow, so the list, Shuffle and Download have them all.
            while loaded.continuation != nil, loaded.tracks.count < 5_000, !Task.isCancelled {
                let before = loaded.tracks.count
                try await music.loadRest(of: &loaded, limit: before + 1)
                page = loaded
                if loaded.tracks.count == before { break }
            }
        } catch {
            if page == nil { problem = "This list did not load: \(PlayerController.describe(error))" }
        }
    }
}

/// An album's artist: a small round picture and the name, which open the artist's page.
private struct ArtistLine: View {
    let name: String
    let browseId: String
    @Environment(MusicService.self) private var music
    @Environment(LibraryStore.self) private var library
    @Environment(AppScreens.self) private var screens
    @State private var loaded: URL?

    var body: some View {
        let picture = library.library.followed.first { $0.browseId == browseId }?.thumbnail ?? loaded
        Button {
            screens.open(.artist(MediaItem(kind: .artist, title: name, browseId: browseId)))
        } label: {
            HStack(spacing: 8) {
                if let picture { Artwork(url: picture, size: 20, corner: 10, circle: true) }
                Text(name).font(.footnote.bold()).lineLimit(1)
            }
            .frame(minHeight: 28)
            .contentShape(Rectangle())
        }
        .buttonStyle(.tap)
        .task {
            guard picture == nil else { return }
            loaded = try? await music.artist(browseId).thumbnail
        }
    }
}

/// One track of an album or playlist: artwork (not in an album, where all are the same), title,
/// artist, a tick on saved songs in an album, and the menu.
private struct TrackRow: View {
    let track: MediaItem
    let inAlbum: Bool
    /// While songs are picked: whether this one is; nil otherwise.
    var picked: Bool?
    let action: () -> Void
    @Environment(PlayerController.self) private var player
    @Environment(LibraryStore.self) private var library

    var body: some View {
        HStack(spacing: 12) {
            Button(action: action) {
                HStack(spacing: 12) {
                    if let picked {
                        Image(systemName: picked ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(picked ? Color.appAccent : .secondary)
                            .font(.title3)
                            .accessibilityHidden(true)
                    }
                    if !inAlbum { Artwork(url: track.thumbnail, size: 48, corner: 4) }
                    VStack(alignment: .leading, spacing: 2) {
                        PlayingTitle(track).lineLimit(1)
                        HStack(spacing: 4) {
                            DownloadMark(videoId: track.videoId)
                            if track.isExplicit == true { ExplicitMark() }
                            Text(track.artist).font(.footnote).foregroundStyle(.secondary).lineLimit(1)
                        }
                    }
                    Spacer(minLength: 0)
                    if inAlbum, library.isLiked(track.videoId) {
                        Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.appAccent).accessibilityLabel("Liked")
                    }
                }
                .frame(minHeight: 48)
                .contentShape(Rectangle())
            }
            .buttonStyle(.tap)
            .accessibilityAddTraits(picked == true ? .isSelected : [])
            SongMoreButton(item: track)
        }
        .padding(.vertical, 8)
        .opacity(!player.canStream && !player.downloads.contains(track.videoId) ? 0.4 : 1)
        .holdOptions(track)
    }
}
