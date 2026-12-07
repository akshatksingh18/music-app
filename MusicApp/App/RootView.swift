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
        ZStack {
            WebViewContainer(webView: player.webView)
                .ignoresSafeArea(edges: .bottom)
            tabs
                .opacity(screens.showPage ? 0 : 1)
                .allowsHitTesting(!screens.showPage)
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            if screens.showPage { pageBar }
        }
        .sheet(isPresented: $screens.showPlayer) { PlayerView() }
        .sheet(isPresented: $screens.showSettings) { SettingsView() }
        // The song's artist and album links and lyrics tab, for its menus and the player.
        .task(id: player.state.videoId) { await music.loadQueue() }
    }

    private var tabs: some View {
        @Bindable var screens = screens
        return TabView(selection: $screens.tab) {
            SwiftUI.Tab("Home", systemImage: "house", value: AppScreens.Tab.home) {
                NavigationStack(path: $screens.homePath) { HomeView().withRoutes() }
            }
            SwiftUI.Tab("Search", systemImage: "magnifyingglass", value: AppScreens.Tab.search) {
                NavigationStack(path: $screens.searchPath) { SearchView().withRoutes() }
            }
            SwiftUI.Tab("Library", systemImage: "books.vertical", value: AppScreens.Tab.library) {
                NavigationStack(path: $screens.libraryPath) { LibraryView().withRoutes() }
            }
        }
        .tabViewBottomAccessory { MiniPlayer() }
        .background(Color.black)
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
                .buttonStyle(.borderedProminent)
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
            switch route {
            case .mood(let mood): MoodView(mood: mood)
            case .artist(let item): ArtistView(item: item)
            case .artistSongs(let name): ArtistSongsView(name: name)
            case .collection(let item): CollectionView(item: item)
            case .history: HistoryView()
            case .localPlaylist(let id): LocalPlaylistView(id: id)
            case .stats: StatsView()
            case .hidden: HiddenSongsView()
            }
        }
    }
}
