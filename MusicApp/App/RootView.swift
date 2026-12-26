import SwiftUI

/// The app: Home, Search and Library tabs with the mini player above the tab bar. The YouTube
/// Music page always stays in the window behind them (it plays the music); Settings can bring it
/// to the front for signing in.
struct RootView: View {
    @Environment(PlayerController.self) private var player
    @Environment(AppScreens.self) private var screens
    @Environment(MusicService.self) private var music

    var body: some View {
        @Bindable var screens = screens
        ZStack(alignment: .topLeading) {
            // The download page, covered by the main page (Downloader.pageSize says why).
            WebViewContainer(webView: player.downloader.webView, covered: true)
                .frame(width: Downloader.pageSize.width, height: Downloader.pageSize.height)
                // Takes no room, so it never stretches the app (a small phone, the keyboard).
                .frame(width: 0, height: 0, alignment: .topLeading)
                .allowsHitTesting(false)
            // Covered by the tabs, VoiceOver would still read it; for signing in it must.
            WebViewContainer(webView: player.webView, covered: !screens.showPage)
                .ignoresSafeArea(edges: .bottom)
            tabs
                .opacity(screens.showPage ? 0 : 1)
                .allowsHitTesting(!screens.showPage)
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            if screens.showPage {
                pageBar
            } else if !player.isOnline {
                notice("No internet connection", detail: player.downloads.songs.isEmpty ? "Music and pages come back when it does." : "Your downloads still play.",
                       action: downloadsAction)
            } else if player.settings.offlineMode {
                notice("Offline mode", detail: "Only downloads play; downloading is paused.",
                       action: ("Turn off", {
                           var settings = player.settings
                           settings.offlineMode = false
                           player.updateSettings(settings)
                       }))
            } else if player.loadError != nil, !player.isLoading {
                notice("YouTube Music did not load", detail: player.loadError ?? "", action: ("Try again", { player.reload() }))
            }
        }
        .overlay(alignment: .bottom) {
            // The player and queue sheets show the notice themselves.
            if !screens.showPlayer, !screens.showDockQueue { UndoToast().padding(.bottom, 124) }
        }
        // Over the app, not a full-screen cover: a cover takes what is behind it out of the window,
        // and YouTube Music's page must stay there to play.
        .accessibilityHidden(screens.showPlayer)
        .overlay {
            ZStack {
                if screens.showPlayer { PlayerView().songSheets().transition(.move(edge: .bottom)) }
            }
            .animation(.snappy(duration: 0.32), value: screens.showPlayer)
        }
        .songSheets()
        .createSheets()
        .sheet(isPresented: $screens.showDockQueue, onDismiss: screens.dockQueueClosed) {
            QueueView().songSheets()
        }
        // The song's artist and album links and lyrics tab, for its menus and the player.
        .task(id: player.canStream ? player.state.videoId : nil) { await music.loadQueue() }
    }

    private var tabs: some View {
        @Bindable var screens = screens
        // Through `select`, so a tap on the tab in front takes it back to its main page.
        let picked = Binding(get: { screens.tab }, set: { screens.select($0) })
        return TabView(selection: picked) {
            SwiftUI.Tab("Home", systemImage: "house", value: AppScreens.Tab.home) {
                NavigationStack(path: $screens.homePath) { HomeView().appPage().aboveDock().pullsDrawer().withRoutes() }
                    .toolbar(.hidden, for: .tabBar)
            }
            SwiftUI.Tab("Search", systemImage: "magnifyingglass", value: AppScreens.Tab.search) {
                NavigationStack(path: $screens.searchPath) { SearchView().appPage().aboveDock().pullsDrawer().withRoutes() }
                    .toolbar(.hidden, for: .tabBar)
            }
            SwiftUI.Tab("Your Library", systemImage: "books.vertical", value: AppScreens.Tab.library) {
                NavigationStack(path: $screens.libraryPath) { LibraryView().appPage().aboveDock().pullsDrawer().withRoutes() }
                    .toolbar(.hidden, for: .tabBar)
            }
        }
        .overlay { if screens.showCreate { CreateCard().transition(.opacity) } }
        .overlay(alignment: .bottom) { ListeningDock() }
        .overlay { if screens.showDrawer { SideDrawer() } }
        .background(Color.appPage)
        // The keyboard covers the player and tabs instead of lifting them over the page; each
        // page still makes room for the keyboard itself.
        .ignoresSafeArea(.keyboard, edges: .bottom)
    }

    /// With no connection, the banner opens Downloads when there are any.
    private var downloadsAction: (String, () -> Void)? {
        guard !player.downloads.songs.isEmpty else { return nil }
        let screens = screens
        return ("Downloads", { screens.open(.downloads) })
    }

    /// A plain strip above the tabs when the connection or the page is down.
    private func notice(_ title: String, detail: String, action: (String, () -> Void)?) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "wifi.exclamationmark").foregroundStyle(.orange).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.subheadline.bold())
                Text(detail).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 0)
            if let action {
                Button(action.0, action: action.1).buttonStyle(.bordered).controlSize(.small)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(.bar)
    }

    private var pageBar: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("YouTube Music page").font(.headline)
                Text(player.state.loggedIn ? "Signed in" : "Sign in with the spare account only")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            if player.isLoading { ProgressView() }
            Button("Done") { screens.showPage = false }
                .mainButton()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(.bar)
    }
}

private extension View {
    /// The pages a tab can push.
    func withRoutes() -> some View {
        navigationDestination(for: Route.self) { route in
            routeView(route).appPage().aboveDock()
        }
    }

    @ViewBuilder
    private func routeView(_ route: Route) -> some View {
        switch route {
        case .mood(let mood): MoodView(mood: mood)
        case .artist(let item): ArtistView(item: item)
        case .artistSongs(let name): ArtistSongsView(name: name)
        case .collection(let item): CollectionView(item: item)
        case .history: HistoryView()
        case .whatsNew: WhatsNewView()
        case .localPlaylist(let id): LocalPlaylistView(id: id)
        case .smartPlaylist(let id): SmartPlaylistView(id: id)
        case .bookmarks: BookmarksView()
        case .later: ListenLaterView()
        case .qrCode(let item): QRCodeView(item: item)
        case .songCard(let item): SongCardView(item: item)
        case .playlistInsights(let id): PlaylistInsightsView(id: id)
        case .stats: StatsView()
        case .hidden: HiddenSongsView()
        case .recentlyDeleted: RecentlyDeletedView()
        case .liked: LikedSongsPage()
        case .downloads: DownloadsView()
        case .offlineGroup(let group): OfflineGroupView(group: group)
        case .seeAll(let shelf): SeeAllView(shelf: shelf)
        case .folder(let name): PlaylistFolderView(name: name)
        case .librarySearch: LibrarySearchView()
        case .madeForYou: MadeForYouPage()
        case .settings(let query): SettingsView(query: query)
        }
    }
}
