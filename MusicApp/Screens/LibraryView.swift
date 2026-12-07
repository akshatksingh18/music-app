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
    @State private var savedPlaylists: [MediaItem] = []
    @State private var savedAlbums: [MediaItem] = []
    @State private var albumsProblem: String?
    @State private var naming = false
    @State private var newName = ""
    @State private var importing = false
    @State private var likedFilter = ""
    @State private var likedOrder: LikedOrder = .recent

    enum LikedOrder: String, CaseIterable { case recent = "Recently liked", title = "Title", artist = "Artist" }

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
                Menu("Add", systemImage: "plus") {
                    Button("New playlist", systemImage: "music.note.list") {
                        newName = ""
                        naming = true
                    }
                    Button("Import from Spotify", systemImage: "square.and.arrow.down") { importing = true }
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button("Settings", systemImage: "gearshape") { screens.showSettings = true }
            }
        }
        .sheet(isPresented: $importing) { SpotifyImportView() }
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
            LibraryRow(title: "Liked songs", subtitle: "\(library.library.liked.count) songs · on this phone") {
                Image(systemName: "heart.fill").foregroundStyle(.white).frame(width: 56, height: 56)
                    .background(Color.appAccent, in: RoundedRectangle(cornerRadius: 6))
            }
        }
        .buttonStyle(.plain)
        NavigationLink(value: Route.history) {
            LibraryRow(title: "History", subtitle: "\(library.library.history.count) plays · last \(LocalLibrary.historyDays) days") {
                Image(systemName: "clock").frame(width: 56, height: 56)
                    .background(Color.surfaceRaised, in: RoundedRectangle(cornerRadius: 6))
            }
        }
        .buttonStyle(.plain)
        NavigationLink(value: Route.stats) {
            LibraryRow(title: "Your stats", subtitle: statsLine) {
                Image(systemName: "chart.bar").frame(width: 56, height: 56)
                    .background(Color.surfaceRaised, in: RoundedRectangle(cornerRadius: 6))
            }
        }
        .buttonStyle(.plain)
        ForEach(library.library.orderedPlaylists) { playlist in
            NavigationLink(value: Route.localPlaylist(playlist.id)) {
                LibraryRow(title: playlist.name, subtitle: (playlist.pinned ? "Pinned · " : "") + "\(playlist.items.count) songs · your playlist") {
                    PlaylistCover(items: playlist.items, size: 56)
                }
            }
            .buttonStyle(.plain)
            .contextMenu {
                Button("Play", systemImage: "play.fill") { music.playLocalPlaylist(playlist.id, shuffled: false) }
                Button("Shuffle", systemImage: "shuffle") { music.playLocalPlaylist(playlist.id, shuffled: true) }
                Button(playlist.pinned ? "Unpin" : "Pin to top", systemImage: playlist.pinned ? "pin.slash" : "pin") {
                    library.togglePin(playlist.id)
                }
                Button("Duplicate", systemImage: "plus.square.on.square") { library.duplicatePlaylist(playlist.id) }
            }
        }
        if !library.library.hidden.isEmpty {
            NavigationLink(value: Route.hidden) {
                LibraryRow(title: "Hidden songs", subtitle: "\(library.library.hidden.count) songs never played") {
                    Image(systemName: "eye.slash").frame(width: 56, height: 56)
                        .background(Color.surfaceRaised, in: RoundedRectangle(cornerRadius: 6))
                }
            }
            .buttonStyle(.plain)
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
        let top = library.library.topArtists(limit: 10)
        if !top.isEmpty {
            SectionHeader("Artists you play most")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 12) {
                    ForEach(top) { artist in
                        NavigationLink(value: artistRoute(artist)) {
                            VStack(spacing: 6) {
                                Artwork(url: artist.sample.thumbnail, size: 84, circle: true)
                                Text(artist.name).font(.caption).lineLimit(1)
                            }
                            .frame(width: 84)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var likedSongs: some View {
        let all = library.library.liked
        let liked = sortedLiked(all)
        if all.isEmpty {
            Text("Songs you like appear here. Use the heart in the player or Like in any song's menu, or import them from Spotify with +.")
                .foregroundStyle(.secondary).padding(.vertical, 30)
        } else {
            HStack(spacing: 8) {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                    TextField("Find in liked songs", text: $likedFilter).autocorrectionDisabled()
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .background(Color.surfaceRaised, in: RoundedRectangle(cornerRadius: 8))
                Menu {
                    Picker("Sort", selection: $likedOrder) {
                        ForEach(LikedOrder.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                } label: {
                    Image(systemName: "arrow.up.arrow.down").frame(width: 36, height: 36)
                }
            }
            .padding(.bottom, 10)
            PlayShuffleButtons(list: liked, name: "Liked songs")
            if liked.isEmpty {
                Text("No liked songs match.").foregroundStyle(.secondary).padding(.vertical, 20)
            }
            ForEach(Array(liked.enumerated()), id: \.element.id) { index, item in
                ItemRow(item: item, isCurrent: item.videoId == player.state.videoId, showsDuration: true) {
                    music.play(list: liked, startingAt: index, name: "Liked songs")
                }
            }
        }
    }

    @ViewBuilder
    private var albums: some View {
        if !player.state.loggedIn {
            Text("Albums saved in your YouTube Music library appear here once you are signed in.")
                .foregroundStyle(.secondary).padding(.vertical, 30)
        } else if let albumsProblem {
            LoadProblem(message: albumsProblem) { Task { await loadAlbums() } }
        } else if savedAlbums.isEmpty {
            Text("No saved albums yet.").foregroundStyle(.secondary).padding(.vertical, 30)
                .task { await loadAlbums() }
        } else {
            ForEach(savedAlbums) { item in
                ItemRow(item: item) { screens.openOrPlay(item, music) }
            }
        }
    }

    @ViewBuilder
    private var artists: some View {
        let top = library.library.topArtists(limit: 50)
        if top.isEmpty {
            Text("The artists you play most appear here.").foregroundStyle(.secondary).padding(.vertical, 30)
        }
        ForEach(top) { artist in
            NavigationLink(value: artistRoute(artist)) {
                LibraryRow(title: artist.name, subtitle: "\(artist.plays) plays") {
                    Artwork(url: artist.sample.thumbnail, size: 56, circle: true)
                }
            }
            .buttonStyle(.plain)
        }
    }

    private var statsLine: String {
        let week = ListeningStats(history: library.library.history, days: 7, now: Date())
        let streak = week.streak > 1 ? " · \(week.streak)-day streak" : ""
        return "\(week.minutes) minutes this week" + streak
    }

    private func sortedLiked(_ all: [MediaItem]) -> [MediaItem] {
        let query = likedFilter.trimmingCharacters(in: .whitespaces)
        let found = query.isEmpty ? all : all.filter {
            $0.title.localizedCaseInsensitiveContains(query) || $0.artist.localizedCaseInsensitiveContains(query)
                || $0.album.localizedCaseInsensitiveContains(query)
        }
        switch likedOrder {
        case .recent: return found
        case .title: return found.sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
        case .artist:
            return found.sorted {
                let order = $0.artist.localizedCaseInsensitiveCompare($1.artist)
                return order == .orderedSame ? $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending : order == .orderedAscending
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
        do {
            savedAlbums = try await music.libraryAlbums()
            albumsProblem = nil
        } catch {
            albumsProblem = "Albums did not load: \(PlayerController.describe(error))"
        }
    }
}

private struct LibraryRow<Icon: View>: View {
    let title: String
    let subtitle: String
    @ViewBuilder var icon: () -> Icon

    var body: some View {
        HStack(spacing: 12) {
            icon()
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

struct PlayShuffleButtons: View {
    let list: [MediaItem]
    let name: String
    @Environment(MusicService.self) private var music
    @Environment(LibraryStore.self) private var library

    var body: some View {
        HStack(spacing: 10) {
            Button("Play", systemImage: "play.fill") { music.play(list: library.library.playable(list), startingAt: 0, name: name) }
                .buttonStyle(.borderedProminent)
            Button("Shuffle", systemImage: "shuffle") { music.shuffle(list: list, name: name) }
                .buttonStyle(.bordered)
        }
        .padding(.bottom, 10)
        .disabled(list.isEmpty)
    }
}

/// History: every song played in the last 90 days, newest first.
struct HistoryView: View {
    @Environment(MusicService.self) private var music
    @Environment(LibraryStore.self) private var library

    var body: some View {
        let plays = library.library.history
        let items = plays.map(\.item)
        List {
            ForEach(Array(plays.enumerated()), id: \.offset) { index, play in
                ItemRow(item: play.item) { music.play(list: items, startingAt: index, name: "History") }
                    .queueSwipes(play.item, music)
            }
        }
        .listStyle(.plain)
        .overlay { if plays.isEmpty { Text("Nothing played yet.").foregroundStyle(.secondary) } }
        .navigationTitle("History")
    }
}

/// A playlist on the phone: play, shuffle, find, sort, reorder, remove, rename, pin, duplicate,
/// delete.
struct LocalPlaylistView: View {
    enum Order: String, CaseIterable { case custom = "Your order", title = "Title", artist = "Artist" }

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

    var body: some View {
        if let playlist = library.playlist(id) {
            let shown = arranged(playlist.items)
            let editable = order == .custom && filter.trimmingCharacters(in: .whitespaces).isEmpty
            List {
                HStack(spacing: 14) {
                    PlaylistCover(items: playlist.items, size: 96)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(playlist.name).font(.title3.bold()).lineLimit(2)
                        Text(summary(playlist.items)).font(.footnote).foregroundStyle(.secondary)
                    }
                }
                .listRowSeparator(.hidden)
                PlayShuffleButtons(list: shown, name: playlist.name)
                    .listRowSeparator(.hidden)
                if playlist.items.count > 8 {
                    HStack(spacing: 8) {
                        HStack(spacing: 6) {
                            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                            TextField("Find in playlist", text: $filter).autocorrectionDisabled()
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .background(Color.surfaceRaised, in: RoundedRectangle(cornerRadius: 8))
                        Menu {
                            Picker("Sort", selection: $order) {
                                ForEach(Order.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                            }
                        } label: {
                            Image(systemName: "arrow.up.arrow.down").frame(width: 36, height: 36)
                        }
                    }
                    .listRowSeparator(.hidden)
                }
                ForEach(Array(shown.enumerated()), id: \.element.id) { index, item in
                    ItemRow(item: item, isCurrent: item.videoId == player.state.videoId, showsDuration: true) {
                        music.play(list: shown, startingAt: index, name: playlist.name)
                    }
                    .opacity(library.isHidden(item.videoId) ? 0.45 : 1)
                    .queueSwipes(item, music)
                }
                // Removing and moving use the saved order, so they work only while it is shown whole.
                .onDelete(perform: editable ? { (offsets: IndexSet) in library.removeItems(at: offsets, fromPlaylist: id) } : nil)
                .onMove(perform: editable ? { (source: IndexSet, destination: Int) in
                    library.moveItems(from: source, to: destination, inPlaylist: id)
                } : nil)
            }
            .listStyle(.plain)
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
                ToolbarItem(placement: .topBarTrailing) { EditButton().disabled(!editable) }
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

    private func arranged(_ items: [MediaItem]) -> [MediaItem] {
        let query = filter.trimmingCharacters(in: .whitespaces)
        let found = query.isEmpty ? items : items.filter {
            $0.title.localizedCaseInsensitiveContains(query) || $0.artist.localizedCaseInsensitiveContains(query)
                || $0.album.localizedCaseInsensitiveContains(query)
        }
        switch order {
        case .custom: return found
        case .title: return found.sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
        case .artist:
            return found.sorted {
                let byArtist = $0.artist.localizedCaseInsensitiveCompare($1.artist)
                return byArtist == .orderedSame ? $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending : byArtist == .orderedAscending
            }
        }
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
    let size: CGFloat

    var body: some View {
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

/// Songs Akshat never wants to hear: skipped when they start, left out of lists. Swipe to unhide.
struct HiddenSongsView: View {
    @Environment(LibraryStore.self) private var library

    var body: some View {
        let hidden = library.library.hidden
        List {
            ForEach(hidden) { item in
                HStack(spacing: 12) {
                    Artwork(url: item.thumbnail, size: 44, corner: 5)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.title).lineLimit(1)
                        Text(item.artist).font(.footnote).foregroundStyle(.secondary).lineLimit(1)
                    }
                }
                .swipeActions {
                    Button("Unhide", systemImage: "eye") { library.toggleHidden(item) }.tint(Color.appAccent)
                }
                .contextMenu {
                    Button("Unhide", systemImage: "eye") { library.toggleHidden(item) }
                }
            }
        }
        .listStyle(.plain)
        .overlay {
            if hidden.isEmpty {
                Text("Songs you choose Never play this song for appear here.").foregroundStyle(.secondary).padding()
            }
        }
        .navigationTitle("Hidden songs")
    }
}
