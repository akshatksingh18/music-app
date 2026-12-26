import MusicCore
import SwiftUI

/// Library: liked songs and history (on the phone), playlists (on the phone and saved in the
/// YouTube Music account), saved albums and the artists played most.
struct LibraryView: View {
    enum Part: String, CaseIterable {
        case all = "All", playlists = "Playlists", downloaded = "Downloaded", albums = "Albums"
        case artists = "Artists", songs = "Songs"
    }

    @Environment(MusicService.self) private var music
    @Environment(LibraryStore.self) private var library
    @Environment(PlayerController.self) private var player
    @Environment(AppScreens.self) private var screens

    @State private var section: Part = .all
    /// Under Playlists: only the ones made here, or only YouTube Music's; nil for both.
    @State private var byYou: Bool?
    /// All's sort; the first time, the older by-name choice.
    @AppStorage("mixedOrder") private var mixedOrder: LibraryOrder = UserDefaults.standard.bool(forKey: "mixedByName") ? .name : .recents
    @AppStorage("playlistOrder") private var playlistOrder: PlaylistOrder = .custom
    @AppStorage("albumOrder") private var albumOrder: AlbumOrder = .saved
    /// Only phone playlists kept downloaded (Spotify's Downloaded filter); folders stay.
    @AppStorage("downloadedPlaylistsOnly") private var downloadedOnly = false
    /// Followed artists by name instead of newest follow first.
    @AppStorage("followedByName") private var followedByName = false
    /// Settings → Home & Library's hidden rows of the side drawer.
    static let hiddenKey = "libraryHiddenRows"
    /// Playlists, albums and artists as a grid of covers (Apple Music's) instead of rows.
    @AppStorage("libraryGrid") private var grid = false
    @State private var width: CGFloat = 390
    /// A grid cover's side: three to a row.
    private var tileSide: CGFloat? { grid ? max(((width - 32 - 24) / 3).rounded(.down), 80) : nil }
    @State private var savedPlaylists: [MediaItem] = []
    @State private var savedAlbums: [MediaItem] = []
    @State private var albumsProblem: String?

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                // Songs have their own sort, under their buttons.
                if section == .songs { Color.clear.frame(height: 8) } else { sortRow }
                switch section {
                case .all:
                    pinnedAndLiked
                    MixedLibrary(side: tileSide, order: mixedOrder, account: savedPlaylists + savedAlbums)
                case .downloaded:
                    NavigationLink(value: Route.downloads) {
                        LibraryRow(title: "Downloads", subtitle: "\(MusicService.songs(player.downloads.songs.count)) ready") {
                            IconTile(systemName: "arrow.down.circle")
                        }
                    }
                    .buttonStyle(.plain)
                    OfflineLists(side: tileSide)
                    if !player.downloads.songs.isEmpty {
                        SectionHeader("Ready to play")
                        ForEach(player.downloads.items) { item in
                            ItemRow(item: item) {
                                music.playDownloads(startingWith: item.videoId)
                            }
                        }
                    }
                case .playlists: playlists
                case .songs: likedSongs
                case .albums: albums
                case .artists: artists
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        // The title and chips stay at the top as the page scrolls (Spotify's).
        .safeAreaInset(edge: .top, spacing: 0) {
            VStack(spacing: 0) {
                TabHeader(title: "Your Library") {
                    HStack(spacing: 20) {
                        NavigationLink(value: Route.downloads) { Image(systemName: "arrow.down.circle") }
                            .accessibilityLabel("Downloads")
                        NavigationLink(value: Route.librarySearch) { Image(systemName: "magnifyingglass") }
                            .accessibilityLabel("Search your library")
                        Button("Add", systemImage: "plus") {
                            withAnimation(.snappy(duration: 0.25)) { screens.showCreate = true }
                        }
                    }
                }
                chips
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 8)
            .background { Color.appPage.ignoresSafeArea(edges: .top) }
        }
        .resetsOnRetap(.library) { show(.all) }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        // Spotify's top: the picture, the title and its buttons, no title bar.
        .navigationTitle("Library")
        .toolbar(.hidden, for: .navigationBar)
        .task(id: player.canStream ? player.state.loggedIn : nil) {
            guard player.state.loggedIn else { savedPlaylists = []; savedAlbums = []; albumsProblem = nil; return }
            guard player.canStream else { return }
            let lists = (try? await loadWithRetry { try await music.libraryPlaylists() }) ?? []
            guard !Task.isCancelled else { return }
            savedPlaylists = lists
            await loadAlbums()
        }
    }

    /// One line of chips (Spotify's): a picked one stands alone with a cross before it, and
    /// Playlists then offers whose.
    private var chips: some View {
        SideShelf(spacing: 8, showing: section) {
            if section == .all {
                ForEach(Part.allCases.filter { $0 != .all }, id: \.self) { option in
                    FilterChip(title: option.rawValue, picked: false) { show(option) }.id(option)
                }
            } else {
                Button { show(.all) } label: {
                    Image(systemName: "xmark").font(.footnote.bold())
                        .frame(width: 32, height: 32)
                        .background(Color.chip, in: Circle())
                        .contentShape(Circle().inset(by: -6))
                }
                .buttonStyle(.tap)
                .accessibilityLabel("Clear filter")
                FilterChip(title: section.rawValue, picked: true) { show(.all) }.id(section)
                if section == .playlists {
                    FilterChip(title: "By you", picked: byYou == true) { byYou = byYou == true ? nil : true }
                    FilterChip(title: "By YouTube Music", picked: byYou == false) { byYou = byYou == false ? nil : false }
                }
            }
        }
        .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
    }

    private func show(_ part: Part) {
        withAnimation(.snappy(duration: 0.22)) {
            section = part
            byYou = nil
        }
    }

    /// The sort at the left and rows or covers at the right.
    private var sortRow: some View {
        HStack {
            sortMenu.foregroundStyle(.white)
            Spacer()
            Button(grid ? "List view" : "Grid view", systemImage: grid ? "list.bullet" : "square.grid.2x2") {
                withAnimation(.easeInOut(duration: 0.2)) { grid.toggle() }
            }
            .labelStyle(.iconOnly)
            .font(.body)
            .buttonStyle(.tap)
            .frame(width: 44, height: 44, alignment: .trailing)
        }
        .font(.footnote.weight(.medium)).frame(minHeight: 44)
    }

    @ViewBuilder
    private var sortMenu: some View {
        switch section {
        case .all:
            OptionsButton("Sort by") {
                ChoiceRows(all: LibraryOrder.allCases, picked: $mixedOrder) { $0.rawValue }
            } label: {
                Label(mixedOrder.rawValue, systemImage: "arrow.up.arrow.down")
            }
        case .playlists where library.library.playlists.count > 1:
            OptionsButton("Sort playlists") {
                ChoiceRows(all: PlaylistOrder.allCases, picked: $playlistOrder) { $0.rawValue }
                Toggle("Downloaded only", systemImage: "arrow.down.circle", isOn: $downloadedOnly)
            } label: {
                Label(playlistOrder.rawValue + (downloadedOnly ? ", downloaded" : ""), systemImage: "arrow.up.arrow.down")
            }
            .accessibilityLabel("Sort playlists: \(playlistOrder.rawValue)" + (downloadedOnly ? ", downloaded only" : ""))
        case .albums where library.library.saved.contains { $0.kind == .album } || !savedAlbums.isEmpty:
            OptionsButton("Sort albums") {
                ChoiceRows(all: AlbumOrder.allCases, picked: $albumOrder) { $0.rawValue }
            } label: {
                Label(albumOrder.rawValue, systemImage: "arrow.up.arrow.down")
            }
            .accessibilityLabel("Sort albums: \(albumOrder.rawValue)")
        default:
            EmptyView()
        }
    }

    @ViewBuilder
    private var pinnedAndLiked: some View {
        PinnedRow()
        if let progress = music.importProgress {
            Button { screens.making = .importing } label: {
                LibraryRow(
                    title: progress.finished ? "Spotify import finished" : "Importing from Spotify…",
                    subtitle: "\(progress.matched) of \(progress.total) songs found"
                ) {
                    ProgressView(value: Double(progress.done), total: Double(max(progress.total, 1)))
                        .progressViewStyle(.circular)
                        .frame(width: 64, height: 64)
                        .background(Color.surfaceRaised, in: RoundedRectangle(cornerRadius: 4))
                }
            }
            .buttonStyle(.tap)
        }
        Button { screens.open(.liked) } label: {
            LibraryRow(title: "Liked songs", subtitle: "Playlist • \(MusicService.songs(library.library.liked.count))", pinned: true, source: PlaySource(list: .likedList(library.library.liked.count))) {
                LikedCover(size: 64, corner: 4)
            }
        }
        .buttonStyle(.tap)
        .holdOptions(OptionHead("Liked songs", detail: MusicService.songs(library.library.liked.count), cover: library.library.liked.first?.thumbnail)) {
            Group {
                Button("Play", systemImage: "play.fill") { music.playLiked(shuffled: false) }
                Button("Shuffle", systemImage: "shuffle") { music.playLiked(shuffled: true) }
                QueueSongsButtons(songs: library.library.liked, name: "Liked songs")
            }
            .disabled(library.library.liked.isEmpty)
        }
    }

    @ViewBuilder
    private var playlists: some View {
        pinnedAndLiked
        if let side = tileSide {
            LazyVGrid(columns: LibraryGrid.columns, alignment: .leading, spacing: 18) { playlistEntries(side: side) }
                .padding(.top, 8)
        } else {
            playlistEntries(side: nil)
        }
    }

    /// Folders, then the playlists in none (the others open from their folder): rows, or tiles
    /// `side` wide.
    @ViewBuilder
    private func playlistEntries(side: CGFloat?) -> some View {
        if byYou != false {
            ForEach(library.library.folders, id: \.self) { name in
                FolderRow(name: name, count: library.library.playlists.filter { $0.folder == name }.count, side: side)
            }
            ForEach(library.library.orderedPlaylists(by: playlistOrder).filter {
                $0.folder == nil && (!downloadedOnly || library.library.playlists.count < 2 || player.downloads.isKept(LocalLibrary.phoneListId($0.id)))
            }) { playlist in
                PhonePlaylistRow(playlist: playlist, side: side)
            }
            ForEach(library.library.smartPlaylists) { smart in
                SmartPlaylistRow(smart: smart, side: side)
                    .buttonStyle(.plain)
                    .holdOptions(OptionHead(smart.name, detail: "Smart playlist")) {
                        Button("Play", systemImage: "play.fill") { music.playLocalPlaylist(smart.id, shuffled: false) }
                        Button("Shuffle", systemImage: "shuffle") { music.playLocalPlaylist(smart.id, shuffled: true) }
                    }
            }
        }
        if byYou != true {
            ForEach(library.library.saved.filter { $0.kind != .album }) { item in
                Button { screens.openOrPlay(item, music) } label: {
                    LibraryEntry(title: item.title, subtitle: "Saved playlist" + (item.subtitle.isEmpty ? "" : " · \(item.subtitle)"), side: side, source: PlaySource(list: item)) {
                        Artwork(url: LibraryGrid.cover(item, $0), size: $0, corner: 4)
                    }
                }
                .buttonStyle(.tap)
                .holdOptions(OptionHead(item)) {
                    ItemActions(item: item)
                    Button("Remove from Library", systemImage: "minus.circle") { library.toggleSaved(item) }
                }
            }
            ForEach(savedPlaylists) { item in
                Button { screens.openOrPlay(item, music) } label: {
                    LibraryEntry(title: item.title, subtitle: "saved in YouTube Music", side: side, source: PlaySource(list: item)) {
                        Artwork(url: LibraryGrid.cover(item, $0), size: $0, corner: 4)
                    }
                }
                .buttonStyle(.tap)
                .holdOptions(item)
            }
        }
    }

    private var likedSongs: some View {
        LikedSongsList()
    }

    @ViewBuilder
    private var albums: some View {
        let phoneAlbums = albumOrder.sorted(library.library.saved.filter { $0.kind == .album })
        if !phoneAlbums.isEmpty {
            SectionHeader("Saved in this app")
            entries(phoneAlbums) { item in
                PinButton(item: item)
                Button("Remove from Library", systemImage: "minus.circle") { library.toggleSaved(item) }
            }
        }
        if !player.state.loggedIn {
            Text(phoneAlbums.isEmpty
                 ? "Save an album with + on its page. Albums saved in your YouTube Music account appear here once you are signed in."
                 : "Albums saved in your YouTube Music account appear here once you are signed in.")
                .foregroundStyle(.secondary).padding(.vertical, 30)
        } else if !player.canStream && savedAlbums.isEmpty {
            Text("Connect to load account albums.").foregroundStyle(.secondary).padding(.vertical, 24)
        } else if let albumsProblem {
            LoadProblem(message: albumsProblem) { Task { await loadAlbums() } }
        } else if savedAlbums.isEmpty {
            Text(phoneAlbums.isEmpty ? "No saved albums yet. Save one with + on its page." : "")
                .foregroundStyle(.secondary).padding(.vertical, phoneAlbums.isEmpty ? 30 : 0)
        } else {
            if !phoneAlbums.isEmpty { SectionHeader("In your YouTube Music account") }
            entries(albumOrder.sorted(savedAlbums)) { item in ItemActions(item: item) }
        }
    }

    @ViewBuilder
    private var artists: some View {
        let top = library.library.topArtists(limit: 50)
        let followed = followedByName
            ? library.library.followed.sortedByTitle()
            : library.library.followed
        if !followed.isEmpty {
            SectionHeader(title: "Following") {
                if followed.count > 1 {
                    OptionsButton("Sort artists") {
                        ChoiceRows(all: [false, true], picked: $followedByName) { $0 ? "Name" : "Recently followed" }
                    } label: {
                        Label(followedByName ? "Name" : "Recently followed", systemImage: "arrow.up.arrow.down")
                    }
                    .accessibilityLabel("Sort artists: \(followedByName ? "name" : "recently followed")")
                }
            }
            gridOrList {
                ForEach(followed) { artist in
                    NavigationLink(value: Route.artist(artist)) {
                        LibraryEntry(title: artist.title, subtitle: "Artist you follow", side: tileSide, centered: true, source: PlaySource(list: artist)) {
                            Artwork(url: LibraryGrid.cover(artist, $0), size: $0, circle: true)
                        }
                    }
                    .buttonStyle(.plain)
                    .holdOptions(OptionHead(artist)) {
                        PinButton(item: artist)
                        Button("Unfollow", systemImage: "minus.circle") { library.toggleFollow(artist) }
                    }
                }
            }
            if !top.isEmpty { SectionHeader("Played most") }
        }
        if top.isEmpty, followed.isEmpty {
            Text("Artists you follow and the ones you play most appear here. Follow an artist from their page.")
                .foregroundStyle(.secondary).padding(.vertical, 30)
        }
        gridOrList {
            ForEach(top) { artist in
                NavigationLink(value: artistRoute(artist)) {
                    LibraryEntry(title: artist.name, subtitle: "\(artist.plays) plays", side: tileSide, centered: true) {
                        Artwork(url: LibraryGrid.cover(artist.sample, $0), size: $0, circle: true)
                    }
                }
                .buttonStyle(.plain)
                .holdOptions(OptionHead(artist.name, cover: artist.sample.thumbnail, circle: true)) { ArtistTopSongsButtons(name: artist.name, id: artist.sample.artistId) }
            }
        }
    }

    /// Entries in a three-column grid in the grid view, else as they are (rows).
    @ViewBuilder
    private func gridOrList<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        if grid {
            LazyVGrid(columns: LibraryGrid.columns, alignment: .leading, spacing: 18) { content() }
                .padding(.vertical, 8)
        } else {
            content()
        }
    }

    /// Albums as rows (tap opens, the item menu on a long press) or as grid tiles.
    @ViewBuilder
    private func entries<Actions: View>(_ items: [MediaItem], @ViewBuilder menu: @escaping (MediaItem) -> Actions) -> some View {
        if grid {
            gridOrList {
                ForEach(items) { item in
                    Button { screens.openOrPlay(item, music) } label: {
                        LibraryEntry(title: item.title, subtitle: item.artist.isEmpty ? item.subtitle : item.artist, side: tileSide, source: PlaySource(list: item)) {
                            Artwork(url: LibraryGrid.cover(item, $0), size: $0, corner: 4)
                        }
                    }
                    .buttonStyle(.tap)
                    .holdOptions(OptionHead(item)) { menu(item) }
                }
            }
        } else {
            ForEach(items) { item in
                ItemRow(item: item, holdOpensMenu: false) { screens.openOrPlay(item, music) }
                    .holdOptions(OptionHead(item)) { menu(item) }
            }
        }
    }

    /// The artist's YouTube Music page when a played song linked it, else a songs search.
    private func artistRoute(_ artist: ArtistPlays) -> Route {
        let linked = library.library.history.first { $0.item.artist == artist.name && $0.item.artistId != nil }?.item.artistId
        guard let linked else { return .artistSongs(artist.name) }
        return .artist(MediaItem(kind: .artist, title: artist.name, browseId: linked))
    }

    private func loadAlbums() async {
        guard player.canStream else { return }
        do {
            let albums = try await music.libraryAlbums()
            guard !Task.isCancelled, player.state.loggedIn else { return }
            savedAlbums = albums
            albumsProblem = nil
        } catch {
            guard !Task.isCancelled else { return }
            albumsProblem = "Albums did not load: \(PlayerController.describe(error))"
        }
    }
}
