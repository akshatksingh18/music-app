import MusicCore
import SwiftUI

/// Library: liked songs and history (on the phone), playlists (on the phone and saved in the
/// YouTube Music account), saved albums and the artists played most.
struct LibraryView: View {
    enum Part: String, CaseIterable {
        case all = "All", playlists = "Playlists", downloaded = "Downloaded", albums = "Albums"
        case artists = "Artists", songs = "Songs", tools = "Library tools"
    }

    @Environment(MusicService.self) private var music
    @Environment(LibraryStore.self) private var library
    @Environment(PlayerController.self) private var player
    @Environment(AppScreens.self) private var screens

    @State private var section: Part = .all
    @AppStorage("mixedByName") private var byName = false
    @AppStorage("playlistOrder") private var playlistOrder: PlaylistOrder = .custom
    @AppStorage("albumOrder") private var albumOrder: AlbumOrder = .saved
    /// Only phone playlists kept downloaded (Spotify's Downloaded filter); folders stay.
    @AppStorage("downloadedPlaylistsOnly") private var downloadedOnly = false
    /// Followed artists by name instead of newest follow first.
    @AppStorage("followedByName") private var followedByName = false
    /// Settings → Home & Library's hidden rows.
    static let hiddenKey = "libraryHiddenRows"
    @AppStorage(hiddenKey) private var hiddenRows = ""
    /// Playlists, albums and artists as a grid of covers (Apple Music's) instead of rows.
    @AppStorage("libraryGrid") private var grid = false
    @State private var width: CGFloat = 390
    /// A grid cover's side: three to a row.
    private var tileSide: CGFloat? { grid ? max(((width - 32 - 24) / 3).rounded(.down), 80) : nil }
    @State private var savedPlaylists: [MediaItem] = []
    @State private var savedAlbums: [MediaItem] = []
    @State private var albumsProblem: String?
    @State private var naming = false
    @State private var newName = ""
    @State private var importing = false
    @State private var makingSmart = false

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                TabHeader(title: "Your Library") {
                    HStack(spacing: 20) {
                        NavigationLink(value: Route.librarySearch) { Image(systemName: "magnifyingglass") }
                            .accessibilityLabel("Search your library")
                        Menu("Add", systemImage: "plus") {
                            Button("New playlist", systemImage: "music.note.list") {
                                newName = ""
                                naming = true
                            }
                            Button("New smart playlist", systemImage: "wand.and.stars") { makingSmart = true }
                            Button("Import from Spotify or CSV", systemImage: "square.and.arrow.down") { importing = true }
                        }
                    }
                }
                chips
                switch section {
                case .all:
                    LibraryQuickLinks(hidden: LibraryShortcut.hidden(in: hiddenRows))
                    pinnedAndLiked
                    MixedLibrary(side: tileSide, byName: byName, account: savedPlaylists + savedAlbums)
                    tools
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
                            ItemRow(item: item, isCurrent: player.state.videoId == item.videoId) {
                                music.playDownloads(startingWith: item.videoId)
                            }
                        }
                    }
                case .tools: tools
                case .playlists: playlists
                case .songs: likedSongs
                case .albums: albums
                case .artists: artists
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .resetsOnRetap(.library) { section = .all }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        // Spotify's top: the Settings gear, the title and its buttons, no title bar.
        .navigationTitle("Library")
        .toolbar(.hidden, for: .navigationBar)
        .sheet(isPresented: $importing) { SpotifyImportView() }
        .sheet(isPresented: $makingSmart) { SmartPlaylistForm(smart: SmartPlaylist(name: "")) }
        .alert("New playlist", isPresented: $naming) {
            TextField("Name", text: $newName)
            Button("Cancel", role: .cancel) {}
            Button("Create") { library.createPlaylist(named: newName) }
        }
        .task(id: player.canStream ? player.state.loggedIn : nil) {
            guard player.state.loggedIn else { savedPlaylists = []; savedAlbums = []; albumsProblem = nil; return }
            guard player.canStream else { return }
            let lists = (try? await loadWithRetry { try await music.libraryPlaylists() }) ?? []
            guard !Task.isCancelled else { return }
            savedPlaylists = lists
            await loadAlbums()
        }
    }

    private var chips: some View {
        VStack(spacing: 4) {
            // One line each, scrolling sideways when larger text does not fit them all (Spotify's).
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(Part.allCases.filter { $0 != .tools }, id: \.self) { option in
                        Button(option.rawValue) { section = option }
                            .font(.subheadline.weight(.semibold))
                            .lineLimit(1)
                            .fixedSize()
                            .padding(.horizontal, 14)
                            .padding(.vertical, 7)
                            .background(option == section ? Color.appAccent : Color.surface, in: Capsule())
                            .foregroundStyle(option == section ? Color.black : Color.primary)
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(option == section ? .isSelected : [])
                    }
                }
            }
            .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
            HStack {
                if section == .all {
                    Menu {
                        Picker("Sort", selection: $byName) {
                            Text("Recents").tag(false)
                            Text("Name").tag(true)
                        }
                    } label: {
                        Label(byName ? "Name" : "Recents", systemImage: "arrow.up.arrow.down")
                    }
                }
                Spacer()
                Button("Library tools") { section = section == .tools ? .all : .tools }
                    .foregroundStyle(section == .tools ? Color.appAccent : Color.secondary)
                if section != .songs && section != .tools {
                    Button(grid ? "List view" : "Grid view", systemImage: grid ? "list.bullet" : "square.grid.2x2") {
                        withAnimation(.easeInOut(duration: 0.2)) { grid.toggle() }
                    }
                    .labelStyle(.iconOnly)
                    .font(.title3)
                    .foregroundStyle(.secondary)
                    .buttonStyle(.plain)
                    .frame(width: 44, height: 44)
                }
            }
            .font(.subheadline).frame(minHeight: 44)
        }
        .padding(.bottom, 4)
    }

    @ViewBuilder
    private var pinnedAndLiked: some View {
        PinnedRow()
        if let progress = music.importProgress {
            Button { importing = true } label: {
                LibraryRow(
                    title: progress.finished ? "Spotify import finished" : "Importing from Spotify…",
                    subtitle: "\(progress.matched) of \(progress.total) songs found"
                ) {
                    ProgressView(value: Double(progress.done), total: Double(max(progress.total, 1)))
                        .progressViewStyle(.circular)
                        .frame(width: 56, height: 56)
                        .background(Color.surfaceRaised, in: RoundedRectangle(cornerRadius: 6))
                }
            }
            .buttonStyle(.plain)
        }
        Button { section = .songs } label: {
            LibraryRow(title: "Liked songs", subtitle: "\(MusicService.songs(library.library.liked.count)) · on this phone") {
                LikedCover(size: 56, corner: 6)
            }
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var playlists: some View {
        pinnedAndLiked
        if library.library.playlists.count > 1 {
            HStack {
                Text("Your playlists").font(.subheadline.bold())
                Spacer()
                Menu {
                    Picker("Sort playlists", selection: $playlistOrder) {
                        ForEach(PlaylistOrder.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                    Toggle("Downloaded only", systemImage: "arrow.down.circle", isOn: $downloadedOnly)
                } label: {
                    Label(playlistOrder.rawValue + (downloadedOnly ? ", downloaded" : ""), systemImage: "arrow.up.arrow.down").font(.footnote)
                }
                .accessibilityLabel("Sort playlists: \(playlistOrder.rawValue)" + (downloadedOnly ? ", downloaded only" : ""))
            }
            .padding(.top, 12)
        }
        if let side = tileSide {
            LazyVGrid(columns: LibraryGrid.columns, alignment: .leading, spacing: 18) { playlistEntries(side: side) }
                .padding(.top, 8)
        } else {
            playlistEntries(side: nil)
        }
    }

    @ViewBuilder
    private var tools: some View {
        // Settings → Home & Library can hide these shortcut rows.
        let shortcutsHidden = LibraryShortcut.hidden(in: hiddenRows)
        if section == .tools, !shortcutsHidden.contains(.downloads) {
            NavigationLink(value: Route.downloads) {
                let waiting = player.downloader.state.saved.count
                LibraryRow(title: "Downloads", subtitle: "\(MusicService.songs(player.downloads.songs.count)) · "
                    + (waiting > 0 ? "\(waiting) downloading" : "plays with no connection")) {
                    IconTile(systemName: "arrow.down.circle")
                }
            }
            .buttonStyle(.plain)
        }
        if section == .tools, !shortcutsHidden.contains(.stats) {
            NavigationLink(value: Route.stats) {
                LibraryRow(title: "Your stats", subtitle: statsLine) { IconTile(systemName: "chart.bar") }
            }
            .buttonStyle(.plain)
        }
        if !shortcutsHidden.contains(.listenLater), !library.library.later.isEmpty {
            NavigationLink(value: Route.later) {
                let count = library.library.later.count
                LibraryRow(title: "Listen later", subtitle: count == 1 ? "1 to get to" : "\(count) to get to") {
                    IconTile(systemName: "clock")
                }
            }
            .buttonStyle(.plain)
        }
        if section == .tools, !shortcutsHidden.contains(.bookmarks), !library.library.bookmarks.isEmpty {
            NavigationLink(value: Route.bookmarks) {
                let count = library.library.bookmarks.count
                LibraryRow(title: "Bookmarks", subtitle: count == 1 ? "1 moment" : "\(count) moments") { IconTile(systemName: "bookmark") }
            }
            .buttonStyle(.plain)
        }
        // Last: the songs and artists kept from playing (the Artists tab has the ones played most).
        if !library.library.hidden.isEmpty || !library.library.hiddenArtists.isEmpty || !library.library.snoozed.isEmpty
            || !library.library.unsuggested.isEmpty || !library.library.unsuggestedArtists.isEmpty
            || !library.library.privateSongs.isEmpty {
            NavigationLink(value: Route.hidden) {
                LibraryRow(title: "Hidden", subtitle: library.hiddenSummary) { IconTile(systemName: "eye.slash") }
            }
            .buttonStyle(.plain)
        }
        let deleted = library.library.recentlyDeleted(now: Date()).count
        if deleted > 0 {
            NavigationLink(value: Route.recentlyDeleted) {
                LibraryRow(title: "Recently deleted", subtitle: deleted == 1 ? "1 playlist to restore" : "\(deleted) playlists to restore") {
                    IconTile(systemName: "trash")
                }
            }
            .buttonStyle(.plain)
        }
    }

    /// Folders, then the playlists in none (the others open from their folder): rows, or tiles
    /// `side` wide.
    @ViewBuilder
    private func playlistEntries(side: CGFloat?) -> some View {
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
                .contextMenu {
                    Button("Play", systemImage: "play.fill") { music.playLocalPlaylist(smart.id, shuffled: false) }
                    Button("Shuffle", systemImage: "shuffle") { music.playLocalPlaylist(smart.id, shuffled: true) }
                }
        }
        ForEach(library.library.saved.filter { $0.kind != .album }) { item in
            Button { screens.openOrPlay(item, music) } label: {
                LibraryEntry(title: item.title, subtitle: "Saved playlist" + (item.subtitle.isEmpty ? "" : " · \(item.subtitle)"), side: side) {
                    Artwork(url: LibraryGrid.cover(item, $0), size: $0, corner: 6)
                }
            }
            .buttonStyle(.plain)
            .contextMenu {
                ItemActions(item: item)
                Button("Remove from Library", systemImage: "minus.circle") { library.toggleSaved(item) }
            }
        }
        ForEach(savedPlaylists) { item in
            Button { screens.openOrPlay(item, music) } label: {
                LibraryEntry(title: item.title, subtitle: "saved in YouTube Music", side: side) {
                    Artwork(url: LibraryGrid.cover(item, $0), size: $0, corner: 6)
                }
            }
            .buttonStyle(.plain)
            .contextMenu { ItemActions(item: item) }
        }
    }

    private var likedSongs: some View {
        LikedSongsList()
    }

    @ViewBuilder
    private var albums: some View {
        let phoneAlbums = albumOrder.sorted(library.library.saved.filter { $0.kind == .album })
        if phoneAlbums.count + savedAlbums.count > 1 {
            HStack {
                Spacer()
                Menu {
                    Picker("Sort albums", selection: $albumOrder) {
                        ForEach(AlbumOrder.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                } label: {
                    Label(albumOrder.rawValue, systemImage: "arrow.up.arrow.down").font(.footnote)
                }
                .accessibilityLabel("Sort albums: \(albumOrder.rawValue)")
            }
        }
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
                    Menu {
                        Picker("Sort artists", selection: $followedByName) {
                            Text("Recently followed").tag(false)
                            Text("Name").tag(true)
                        }
                    } label: {
                        Label(followedByName ? "Name" : "Recently followed", systemImage: "arrow.up.arrow.down")
                    }
                    .accessibilityLabel("Sort artists: \(followedByName ? "name" : "recently followed")")
                }
            }
            gridOrList {
                ForEach(followed) { artist in
                    NavigationLink(value: Route.artist(artist)) {
                        LibraryEntry(title: artist.title, subtitle: "Artist you follow", side: tileSide, centered: true) {
                            Artwork(url: LibraryGrid.cover(artist, $0), size: $0, circle: true)
                        }
                    }
                    .buttonStyle(.plain)
                    .contextMenu {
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
                .contextMenu { ArtistTopSongsButtons(name: artist.name, id: artist.sample.artistId) }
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
                        LibraryEntry(title: item.title, subtitle: item.artist.isEmpty ? item.subtitle : item.artist, side: tileSide) {
                            Artwork(url: LibraryGrid.cover(item, $0), size: $0, corner: 6)
                        }
                    }
                    .buttonStyle(.plain)
                    .contextMenu { menu(item) }
                }
            }
        } else {
            ForEach(items) { item in
                ItemRow(item: item) { screens.openOrPlay(item, music) }
                    .contextMenu { menu(item) }
            }
        }
    }

    private var statsLine: String {
        let week = ListeningStats(history: library.library.history, days: 7, now: Date())
        let streak = week.streak > 1 ? " · \(week.streak)-day streak" : ""
        return "\(week.minutes) minutes this week" + streak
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

extension LibraryStore {
    /// "3 songs, 1 artist" for Library's Hidden row.
    var hiddenSummary: String {
        let songs = library.hidden.count, artists = library.hiddenArtists.count, snoozed = library.snoozed.count
        let parts = [songs > 0 ? "\(songs) song\(songs == 1 ? "" : "s")" : nil,
                     artists > 0 ? "\(artists) artist\(artists == 1 ? "" : "s")" : nil]
        let never = parts.compactMap { $0 }.joined(separator: ", ")
        let resting = snoozed > 0 ? "\(snoozed) snoozed" : ""
        let quiet = library.unsuggested.count + library.unsuggestedArtists.count
        let unsuggested = quiet == 0 ? "" : "\(quiet) not suggested"
        let keptPrivate = library.privateSongs.isEmpty ? "" : "\(library.privateSongs.count) private"
        return [never.isEmpty ? "" : never + " never played", resting, unsuggested, keptPrivate]
            .filter { !$0.isEmpty }.joined(separator: " · ")
    }
}
