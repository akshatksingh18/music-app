import MusicCore
import SwiftUI

/// Home combines phone lists and mixes with the account's shelves in the chosen order.
struct HomeView: View {
    @Environment(MusicService.self) private var music
    @Environment(LibraryStore.self) private var library
    @Environment(PlayerController.self) private var player
    @Environment(AppScreens.self) private var screens

    @State private var shelves: [Shelf] = []
    /// YouTube Music's mood chips over Home, and the one picked (Home shows only its shelves).
    @State private var moods: [HomeChip] = []
    @State private var mood: HomeChip?
    /// Settings → Home's hidden sections.
    static let hiddenKey = "homeHiddenSections"
    @AppStorage(hiddenKey) private var hiddenSections = ""
    /// Settings → Home's order of sections.
    static let orderKey = "homeSectionOrder"
    @AppStorage(orderKey) private var sectionOrder = ""
    /// Home's sections Akshat hid in Settings → Home.
    private var hidden: Set<HomeSection> { HomeSection.hidden(in: hiddenSections) }
    @State private var savedPlaylists: [MediaItem] = []
    @State private var problem: String?
    /// When the shelves last loaded and for which sign-in state: coming back to Home reuses them.
    @State private var loaded: (at: Date, signedIn: Bool)?

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                MoodChipRow(moods: player.canStream ? moods : [], picked: $mood)
                if let mood, player.canStream {
                    MoodShelves(mood: mood)
                } else {
                    homeSections
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .resetsOnRetap(.home) { mood = nil }
        // Spotify's top: the profile button (Settings) and the chips, no title bar.
        .navigationTitle("Home")
        .toolbar(.hidden, for: .navigationBar)
        .refreshable {
            guard player.canStream else { return }
            await load()
            if !hidden.contains(.newReleases) { await music.loadReleases(force: true) }
        }
        .task(id: player.canStream && !hidden.contains(.newReleases) ? library.library.followed.map(\.id) : nil) {
            // Hidden, the followed artists' releases are not asked for.
            if player.canStream, !hidden.contains(.newReleases) { await music.loadReleases() }
        }
        .task(id: player.canStream) { await music.loadDiscover() }
        // Again after signing in (the shelves become the account's own) or after half an hour;
        // not each time Home comes back into view.
        .task(id: player.canStream ? player.state.loggedIn : nil) {
            guard player.canStream else { return }
            if let loaded, loaded.signedIn == player.state.loggedIn, Date().timeIntervalSince(loaded.at) < 1800, !shelves.isEmpty { return }
            await load()
        }
    }

    /// Home unfiltered: the downloads when offline, then Home's sections in Settings' order.
    @ViewBuilder
    private var homeSections: some View {
        if !player.canStream {
            // Offline (or offline mode): the downloads come first, in place of a spinner.
            yourDownloads
        } else if let problem, shelves.isEmpty {
            LoadProblem(message: problem) { Task { await load() } }
        } else if shelves.isEmpty {
            ProgressView().frame(maxWidth: .infinity).padding(.vertical, 60)
        }
        signInCard
        ForEach(HomeSection.ordered(in: sectionOrder).filter { !hidden.contains($0) }) { section($0) }
    }

    /// One of Home's own sections, in the order Settings → Home keeps.
    @ViewBuilder
    private func section(_ section: HomeSection) -> some View {
        switch section {
        case .jumpBackIn: jumpBackIn
        case .speedDial: speedDial
        case .pickOfTheDay: pickOfTheDay
        case .listenLater: listenLater
        case .recentlyPlayed: recentlyPlayed
        case .yourWeek: yourWeek
        case .yourMonth: yourMonth
        case .madeForYou: MadeForYouShelf()
        case .newReleases:
            if !music.releases.isEmpty {
                ShelfView(shelf: Shelf(title: "New from artists you follow", items: music.releases, style: .cards))
            }
        case .accountShelves: ForEach(shelves) { ShelfView(shelf: $0) }
        case .yourPlaylists: yourPlaylists
        }
    }

    /// With no stream: what plays now, the songs on the phone.
    @ViewBuilder
    private var yourDownloads: some View {
        let items = player.downloads.items
        SectionHeader(title: "Your downloads") {
            if !items.isEmpty { NavigationLink("See all", value: Route.downloads) }
        }
        if items.isEmpty {
            Text("Nothing downloaded yet. Download songs, albums and playlists while online to play them here without a connection.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
        } else {
            HStack(spacing: 12) {
                Button("Play", systemImage: "play.fill") { music.playDownloads() }
                    .buttonStyle(.borderedProminent)
                Button("Shuffle", systemImage: "shuffle") { music.playDownloads(shuffled: true) }
                    .buttonStyle(.bordered)
            }
            .tint(Color.appAccent)
            .padding(.bottom, 12)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 12) {
                    ForEach(items.prefix(12)) { item in
                        ItemCard(item: item, size: 110) { music.playDownloads(startingWith: item.videoId) }
                    }
                }
            }
        }
    }

    /// Until the spare account signs in: what signing in adds, and the way to do it.
    @ViewBuilder
    private var signInCard: some View {
        if !player.state.loggedIn, !player.isLoading, player.loadError == nil {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "person.crop.circle.badge.plus").font(.title2).foregroundStyle(Color.appAccent).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 6) {
                    Text("Sign in to YouTube Music").font(.headline)
                    Text("With the spare account: Home becomes yours, and Library shows its saved albums and playlists. Likes and playlists in this app work without it.")
                        .font(.footnote).foregroundStyle(.secondary)
                    Button("Sign in") { screens.showPage = true }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.surface, in: RoundedRectangle(cornerRadius: 12))
            .padding(.top, 12)
        }
    }

    /// Eight lists, two to a row, the way Spotify opens Home: played lately first, then filled
    /// from Liked songs, phone playlists, saved lists and followed artists (`HomeTiles`).
    @ViewBuilder
    private var jumpBackIn: some View {
        let tiles = jumpBackInTiles
        if !tiles.isEmpty {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                ForEach(tiles) { item in
                    Button { openList(item) } label: {
                        HStack(spacing: 9) {
                            tileArt(item)
                            Text(item.title).font(.footnote.bold()).lineLimit(2).multilineTextAlignment(.leading)
                            Spacer(minLength: 0)
                        }
                        .frame(minHeight: 50)
                        .background(Color.surface, in: RoundedRectangle(cornerRadius: 5))
                        .clipShape(RoundedRectangle(cornerRadius: 5))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .contextMenu {
                        if item.browseId != LocalLibrary.likedListId, library.library.jumpBackIn.contains(item) {
                            Button("Remove from Jump back in", systemImage: "minus.circle", role: .destructive) {
                                library.forgetList(item)
                            }
                        }
                    }
                }
            }
            .padding(.top, 4)
        }
    }

    /// Speed dial (YouTube Music's): up to nine songs gone back to lately, three to a row; a tap
    /// plays one with its radio, a long press opens its menu.
    @ViewBuilder
    private var speedDial: some View {
        let songs = library.library.playable(Mixes.speedDial(history: library.library.history, now: Date()))
        if songs.count >= 3 {
            SectionHeader("Speed dial")
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), alignment: .leading, spacing: 12) {
                ForEach(songs) { item in
                    ItemCard(item: item, size: 104) { music.play(item, from: "Speed dial") }
                }
            }
        }
    }

    /// Pick of the day (Marvis Pro's): one liked song a day, ones not played lately first; a
    /// tap plays it with its radio.
    @ViewBuilder
    private var pickOfTheDay: some View {
        // Hidden and snoozed songs are left out first, so the day still has a pick.
        let liked = library.library.playable(library.library.liked)
        if let song = Mixes.pickOfTheDay(liked: liked, history: library.library.history, now: Date()) {
            SectionHeader("Pick of the day")
            ItemRow(item: song, note: "One of your liked songs, a new one each day") {
                music.play(song, from: "Pick of the day")
            }
        }
    }

    /// Listen later's first twelve as cards (Apple Podcasts' Home keeps what is waiting apart from
    /// what was started); See all opens the whole list.
    @ViewBuilder
    private var listenLater: some View {
        let items = library.library.later
        if !items.isEmpty {
            SectionHeader(title: "Listen later") {
                Button("See all") { screens.open(.later) }
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 12) {
                    ForEach(items.prefix(12)) { item in
                        ItemCard(item: item, size: 140) { screens.openOrPlay(item, music) }
                    }
                }
            }
        }
    }

    private var jumpBackInTiles: [MediaItem] {
        let phone = library.library
        let liked: [MediaItem] = phone.liked.isEmpty ? [] : [.likedList(phone.liked.count)]
        return HomeTiles.pick([phone.jumpBackIn, liked, phone.orderedPlaylists.map(MediaItem.phoneList),
                               phone.saved, savedPlaylists, phone.followed])
    }

    @ViewBuilder
    private func tileArt(_ item: MediaItem) -> some View {
        if item.browseId == LocalLibrary.likedListId {
            LikedCover(size: 50)
        } else if let id = item.phonePlaylistId, let playlist = library.playlist(id) {
            PlaylistCover(items: playlist.items, cover: playlist.cover, size: 50)
        } else {
            Artwork(url: item.artwork(size: 200), size: 50, corner: 0, circle: false)
        }
    }

    private func openList(_ item: MediaItem) {
        if item.browseId == LocalLibrary.likedListId {
            screens.open(.liked)
        } else if let id = item.phonePlaylistId {
            screens.open(.localPlaylist(id))
        } else {
            screens.openOrPlay(item, music)
        }
    }

    /// The last songs played, each once; tapping one plays it with its radio.
    @ViewBuilder
    private var recentlyPlayed: some View {
        let recent = Mixes.recentlyPlayed(history: library.library.history, limit: 12)
        if !recent.isEmpty {
            SectionHeader("Recently played")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 12) {
                    ForEach(recent) { item in
                        ItemCard(item: item, size: 110) { music.play(item, from: "Recently played") }
                    }
                }
            }
        }
    }

    /// The last seven days in one line (minutes against the week before, top artist); opens Stats.
    @ViewBuilder
    private var yourWeek: some View {
        let recap = WeeklyRecap(history: library.library.history, now: Date())
        if recap.plays > 0 {
            NavigationLink(value: Route.stats) {
                HStack(spacing: 12) {
                    IconTile(systemName: "chart.bar.fill", filled: true, tint: .appAccent)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Your week").font(.headline)
                        Text("\(recap.minutes) min"
                             + (recap.change.map { " (\($0.changeLabel))" } ?? "")
                             + (recap.topArtist.map { " · most \($0.name)" } ?? ""))
                            .font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                    }
                    Spacer()
                    Image(systemName: "chevron.right").foregroundStyle(.tertiary)
                }
                .padding(.top, 20)
            }
            .buttonStyle(.plain)
        }
    }

    /// In a month's first week, last month in one card (My Deezer Month): minutes against the
    /// month before, top artist and song; opens Stats, a long press plays or shares its top songs.
    @ViewBuilder
    private var yourMonth: some View {
        let now = Date()
        // Months are only worked out in a month's first week, when the card can show.
        let months = Calendar.current.component(.day, from: now) <= 7 ? library.library.listeningMonths() : []
        if let month = MonthSummary.recap(in: months, now: now) {
            let songs = library.library.playable(month.songs.map(\.item).filter { $0.videoId != nil })
            NavigationLink(value: Route.stats) {
                HStack(spacing: 12) {
                    IconTile(systemName: "calendar", filled: true, tint: .appAccent)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Your \(month.name)").font(.headline)
                        Text("\(month.minutes.formatted()) min"
                             + (month.change(in: months).map { " (\($0.changeLabel))" } ?? "")
                             + (month.artists.first.map { " · most \($0.name)" } ?? ""))
                            .font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                        if let top = month.songs.first {
                            Text("Top song: \(top.item.title)").font(.caption).foregroundStyle(.secondary).lineLimit(1)
                        }
                    }
                    Spacer()
                    Image(systemName: "chevron.right").foregroundStyle(.tertiary)
                }
                .padding(.top, 20)
            }
            .buttonStyle(.plain)
            .contextMenu {
                if !songs.isEmpty {
                    Button("Play its top \(songs.count)", systemImage: "play.fill") {
                        music.play(list: songs, startingAt: 0, name: "Top songs, \(month.title)")
                    }
                }
                ReceiptShareLink(period: month.title, lines: ListeningReceipt.lines(month.songs), plays: month.plays, minutes: month.minutes)
            }
        }
    }

    @ViewBuilder
    private var yourPlaylists: some View {
        let local = library.library.orderedPlaylists
        if !local.isEmpty || !savedPlaylists.isEmpty {
            SectionHeader("Your playlists")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 12) {
                    ForEach(local) { playlist in
                        NavigationLink(value: Route.localPlaylist(playlist.id)) {
                            VStack(alignment: .leading, spacing: 4) {
                                PlaylistCover(items: playlist.items, cover: playlist.cover, size: 120)
                                Text(playlist.name).font(.subheadline).lineLimit(1)
                                Text(MusicService.songs(playlist.items.count)).font(.caption).foregroundStyle(.secondary)
                            }
                            .frame(width: 120, alignment: .leading)
                        }
                        .buttonStyle(.plain)
                    }
                    ForEach(savedPlaylists) { item in
                        ItemCard(item: item, size: 120) { screens.openOrPlay(item, music) }
                    }
                }
            }
        }
    }

    private func load() async {
        do {
            let feed = try await loadWithRetry { try await music.home() }
            guard !Task.isCancelled else { return }
            shelves = feed.shelves
            moods = feed.chips
            problem = nil
            loaded = (Date(), player.state.loggedIn)
        } catch {
            guard !Task.isCancelled else { return }
            problem = "YouTube Music did not load: \(PlayerController.describe(error))"
        }
        if player.state.loggedIn {
            let lists = (try? await music.libraryPlaylists()) ?? []
            if !Task.isCancelled, player.state.loggedIn { savedPlaylists = lists }
        } else {
            savedPlaylists = []
        }
    }
}

/// One shelf: rows for song lists (first four and Play all), cards for everything else.
struct ShelfView: View {
    let shelf: Shelf
    @Environment(MusicService.self) private var music
    @Environment(AppScreens.self) private var screens

    var body: some View {
        if shelf.style == .rows {
            SectionHeader(title: shelf.title) {
                HStack(spacing: 16) {
                    if shelf.more != nil || shelf.items.count > 4 {
                        Button("See all") { screens.openAll(shelf) }
                    }
                    Button("Play all") { music.play(list: shelf.items, startingAt: 0, name: shelf.title) }
                }
            }
            ForEach(Array(shelf.items.prefix(4))) { item in
                ItemRow(item: item) { open(item) }
            }
        } else {
            SectionHeader(title: shelf.title) {
                if shelf.more != nil {
                    Button("See all") { screens.openAll(shelf) }
                }
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 12) {
                    ForEach(shelf.items) { item in
                        ItemCard(item: item, size: 140) { open(item) }
                    }
                }
            }
        }
    }

    private func open(_ item: MediaItem) {
        if item.isTrack, shelf.style == .rows, let index = shelf.items.firstIndex(of: item) {
            music.play(list: shelf.items, startingAt: index, name: shelf.title)
        } else {
            screens.openOrPlay(item, music)
        }
    }
}
