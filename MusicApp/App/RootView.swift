import SwiftUI

/// The app: Home, Search and Library tabs with the mini player above the tab bar. The YouTube
/// Music page always stays in the window behind them (it plays the music); Settings can bring it
/// to the front for signing in.
struct RootView: View {
    @Environment(PlayerController.self) private var player
    @Environment(AppScreens.self) private var screens

    enum AppTab: Hashable { case home, search, library }
    @State private var tab: AppTab = .home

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
    }

    private var tabs: some View {
        TabView(selection: $tab) {
            SwiftUI.Tab("Home", systemImage: "house", value: AppTab.home) {
                NavigationStack { HomeView().withRoutes() }
            }
            SwiftUI.Tab("Search", systemImage: "magnifyingglass", value: AppTab.search) {
                NavigationStack { SearchView().withRoutes() }
            }
            SwiftUI.Tab("Library", systemImage: "books.vertical", value: AppTab.library) {
                NavigationStack { LibraryView().withRoutes() }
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
            case .artist(let name): ArtistSongsView(name: name)
            case .history: HistoryView()
            case .playlist(let id): LocalPlaylistView(id: id)
            }
        }
    }
}
