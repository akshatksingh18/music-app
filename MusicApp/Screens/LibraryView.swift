import MusicCore
import SwiftUI

/// Library: liked songs and history (on the phone), playlists (on the phone and saved in the
/// YouTube Music account), saved albums and the artists played most.
struct LibraryView: View {
    enum Part: String, CaseIterable { case playlists = "Playlists", songs = "Songs", albums = "Albums", artists = "Artists" }

    @Environment(MusicService.self) private var music
    @Environment(LibraryStore.self) private var library
    @Environment(PlayerController.self) private var player
    @Environment(AppScreens.self) private var screens

    @State private var section: Part = .playlists
    @AppStorage("playlistOrder") private var playlistOrder: PlaylistOrder = .custom
    @AppStorage("albumOrder") private var albumOrder: AlbumOrder = .saved
    /// Only phone playlists kept downloaded (Spotify's Downloaded filter); folders stay.
    @AppStorage("downloadedPlaylistsOnly") private var downloadedOnly = false
    /// Followed artists by name instead of newest follow first.
    @AppStorage("followedByName") private var followedByName = false
    /// Settings → Library's hidden rows.
    static let hiddenKey = "libraryHiddenRows"
    @AppStorage(hiddenKey) private var hiddenRows = ""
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
                chips
                switch section {
                case .playlists: playlists
                case .songs: likedSongs
                case .albums: albums
                case .artists: artists
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .navigationTitle("Library")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink(value: Route.librarySearch) { Image(systemName: "magnifyingglass") }
                    .accessibilityLabel("Search your library")
            }
            ToolbarItem(placement: .topBarTrailing) {
                Menu("Add", systemImage: "plus") {
                    Button("New playlist", systemImage: "music.note.list") {
                        newName = ""
                        naming = true
                    }
                    Button("New smart playlist", systemImage: "wand.and.stars") { makingSmart = true }
                    Button("Import from Spotify or CSV", systemImage: "square.and.arrow.down") { importing = true }
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button("Settings", systemImage: "gearshape") { screens.showSettings = true }
            }
        }
        .sheet(isPresented: $importing) { SpotifyImportView() }
        .sheet(isPresented: $makingSmart) { SmartPlaylistForm(smart: SmartPlaylist(name: "")) }
        .alert("New playlist", isPresented: $naming) {
            TextField("Name", text: $newName)
            Button("Cancel", role: .cancel) {}
            Button("Create") { library.createPlaylist(named: newName) }
        }
        .task(id: player.state.loggedIn) {
            guard player.state.loggedIn else { return }
            savedPlaylists = (try? await loadWithRetry { try await music.libraryPlaylists() }) ?? []
        }
    }

    private var chips: some View {
        HStack(spacing: 8) {
            ForEach(Part.allCases, id: \.self) { option in
                Button(option.rawValue) { section = option }
                    .padding(.horizontal, 13)
                    .padding(.vertical, 7)
                    .background(option == section ? Color.appAccent : Color.surfaceRaised, in: Capsule())
                    .foregroundStyle(option == section ? Color.white : Color.primary)
                    .buttonStyle(.plain)
            }
        }
        .padding(.bottom, 12)
    }

    @ViewBuilder
    private var playlists: some View {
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
                IconTile(systemName: "heart.fill", filled: true)
            }
        }
        .buttonStyle(.plain)
        // Settings → Library can hide these shortcut rows.
        let shortcutsHidden = LibraryShortcut.hidden(in: hiddenRows)
        if !shortcutsHidden.contains(.downloads) {
            NavigationLink(value: Route.downloads) {
                let waiting = player.downloader.queue.count + (player.downloader.current == nil ? 0 : 1)
                LibraryRow(title: "Downloads", subtitle: "\(MusicService.songs(player.downloads.songs.count)) · "
                    + (waiting > 0 ? "\(waiting) downloading" : "plays with no connection")) {
                    IconTile(systemName: "arrow.down.circle")
                }
            }
            .buttonStyle(.plain)
        }
        if !shortcutsHidden.contains(.stats) {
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
        if !shortcutsHidden.contains(.bookmarks), !library.library.bookmarks.isEmpty {
            NavigationLink(value: Route.bookmarks) {
                let count = library.library.bookmarks.count
                LibraryRow(title: "Bookmarks", subtitle: count == 1 ? "1 moment" : "\(count) moments") { IconTile(systemName: "bookmark") }
            }
            .buttonStyle(.plain)
        }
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
        // Folders, then the playlists in none (the others open from their folder).
        ForEach(library.library.folders, id: \.self) { name in
            FolderRow(name: name, count: library.library.playlists.filter { $0.folder == name }.count)
        }
        ForEach(library.library.orderedPlaylists(by: playlistOrder).filter {
            $0.folder == nil && (!downloadedOnly || library.library.playlists.count < 2 || player.downloads.isKept(LocalLibrary.phoneListId($0.id)))
        }) { playlist in
            PhonePlaylistRow(playlist: playlist)
        }
        ForEach(library.library.smartPlaylists) { smart in
            SmartPlaylistRow(smart: smart)
                .buttonStyle(.plain)
                .contextMenu {
                    Button("Play", systemImage: "play.fill") { music.playLocalPlaylist(smart.id, shuffled: false) }
                    Button("Shuffle", systemImage: "shuffle") { music.playLocalPlaylist(smart.id, shuffled: true) }
                }
        }
        ForEach(library.library.saved.filter { $0.kind != .album }) { item in
            Button { screens.openOrPlay(item, music) } label: {
                LibraryRow(title: item.title, subtitle: "Saved playlist" + (item.subtitle.isEmpty ? "" : " · \(item.subtitle)")) {
                    Artwork(url: item.thumbnail, size: 56, corner: 6)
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
                LibraryRow(title: item.title, subtitle: "saved in YouTube Music") {
                    Artwork(url: item.thumbnail, size: 56, corner: 6)
                }
            }
            .buttonStyle(.plain)
            .contextMenu { ItemActions(item: item) }
        }
        // Last: the songs and artists kept from playing (the Artists tab has the ones played most).
        if !library.library.hidden.isEmpty || !library.library.hiddenArtists.isEmpty || !library.library.snoozed.isEmpty
            || !library.library.unsuggested.isEmpty || !library.library.unsuggestedArtists.isEmpty {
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
            ForEach(phoneAlbums) { item in
                ItemRow(item: item) { screens.openOrPlay(item, music) }
                    .contextMenu {
                        PinButton(item: item)
                        Button("Remove from Library", systemImage: "minus.circle") { library.toggleSaved(item) }
                    }
            }
        }
        if !player.state.loggedIn {
            Text(phoneAlbums.isEmpty
                 ? "Save an album with + on its page. Albums saved in your YouTube Music account appear here once you are signed in."
                 : "Albums saved in your YouTube Music account appear here once you are signed in.")
                .foregroundStyle(.secondary).padding(.vertical, 30)
        } else if let albumsProblem {
            LoadProblem(message: albumsProblem) { Task { await loadAlbums() } }
        } else if savedAlbums.isEmpty {
            Text(phoneAlbums.isEmpty ? "No saved albums yet. Save one with + on its page." : "")
                .foregroundStyle(.secondary).padding(.vertical, phoneAlbums.isEmpty ? 30 : 0)
                .task { await loadAlbums() }
        } else {
            if !phoneAlbums.isEmpty { SectionHeader("In your YouTube Music account") }
            ForEach(albumOrder.sorted(savedAlbums)) { item in
                ItemRow(item: item) { screens.openOrPlay(item, music) }
            }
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
            ForEach(followed) { artist in
                NavigationLink(value: Route.artist(artist)) {
                    LibraryRow(title: artist.title, subtitle: "Artist you follow") {
                        Artwork(url: artist.thumbnail, size: 56, circle: true)
                    }
                }
                .buttonStyle(.plain)
                .contextMenu {
                    PinButton(item: artist)
                    Button("Unfollow", systemImage: "minus.circle") { library.toggleFollow(artist) }
                }
            }
            if !top.isEmpty { SectionHeader("Played most") }
        }
        if top.isEmpty, followed.isEmpty {
            Text("Artists you follow and the ones you play most appear here. Follow an artist from their page.")
                .foregroundStyle(.secondary).padding(.vertical, 30)
        }
        ForEach(top) { artist in
            NavigationLink(value: artistRoute(artist)) {
                LibraryRow(title: artist.name, subtitle: "\(artist.plays) plays") {
                    Artwork(url: artist.sample.thumbnail, size: 56, circle: true)
                }
            }
            .buttonStyle(.plain)
            .contextMenu { ArtistTopSongsButtons(name: artist.name, id: artist.sample.artistId) }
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
        do {
            savedAlbums = try await music.libraryAlbums()
            albumsProblem = nil
        } catch {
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
        return [never.isEmpty ? "" : never + " never played", resting, unsuggested].filter { !$0.isEmpty }.joined(separator: " · ")
    }
}

struct LibraryRow<Icon: View>: View {
    let title: String
    let subtitle: String
    @ViewBuilder var icon: () -> Icon

    var body: some View {
        HStack(spacing: 12) {
            icon().accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).lineLimit(1)
                Text(subtitle).font(.footnote).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 5)
        .contentShape(Rectangle())
    }
}

/// A Library row's 56-point square for a symbol: grey, or teal with a white symbol when filled.
struct IconTile: View {
    let systemName: String
    var filled = false
    var tint: Color = .primary

    var body: some View {
        Image(systemName: systemName)
            .foregroundStyle(filled ? Color.white : tint)
            .frame(width: 56, height: 56)
            .background(filled ? Color.appAccent : Color.surfaceRaised, in: RoundedRectangle(cornerRadius: 6))
    }
}

struct PlayShuffleButtons: View {
    let list: [MediaItem]
    let name: String
    /// The list itself, noted for Home's Jump back in.
    var source: MediaItem?
    @Environment(MusicService.self) private var music
    @Environment(LibraryStore.self) private var library

    var body: some View {
        let playable = library.library.playable(list)
        VStack(alignment: .leading, spacing: 8) {
            // Spotify's row: download and Smart shuffle on the left, shuffle and a big play button
            // on the right.
            HStack(spacing: 18) {
                DownloadButton(tracks: list, listId: source?.browseId)
                if source?.browseId?.hasPrefix("phone:") ?? false {
                    Button("Smart shuffle", systemImage: "sparkles") { music.smartShuffle.toggle() }
                        .labelStyle(.iconOnly)
                        .font(.title2)
                        .buttonStyle(.plain)
                        .foregroundStyle(music.smartShuffle ? Color.appAccent : Color.secondary)
                        .accessibilityValue(music.smartShuffle ? "On" : "Off")
                        .accessibilityHint("Mixes suggested songs into shuffles")
                }
                Spacer()
                Button("Shuffle", systemImage: "shuffle") { music.shuffle(list: list, name: name, source: source) }
                    .labelStyle(.iconOnly)
                    .font(.title2)
                    .foregroundStyle(Color.appAccent)
                    .buttonStyle(.plain)
                PlayCircleButton { music.play(list: playable, startingAt: 0, name: name, source: source) }
            }
            // A phone list played in order part way: carry on from the song it was at.
            if let index = music.listProgress.continueIndex(inList: source?.browseId, items: playable) {
                Button {
                    music.play(list: playable, startingAt: index, name: name, source: source)
                } label: {
                    Label("Continue: \(playable[index].title)", systemImage: "arrow.uturn.forward").lineLimit(1)
                }
                .font(.subheadline)
                .foregroundStyle(Color.appAccent)
            }
        }
        .padding(.bottom, 10)
        .disabled(list.isEmpty)
    }
}
