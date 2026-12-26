import MusicCore
import SwiftUI

/// The mini player above the tab bar, in a muted shade of the song's colour (Spotify's); tap it
/// for the full player, hold it for the queue and the song's menu, swipe it for the next or previous song.
struct MiniPlayer: View {
    @Environment(PlayerController.self) private var player
    @Environment(SongColors.self) private var colors
    @Environment(MusicService.self) private var music
    @Environment(LibraryStore.self) private var library
    @Environment(AppScreens.self) private var screens

    @State private var swipes = 0

    private var artwork: URL? {
        if let resume = music.resumeSong { return music.resumeCover(of: resume) }
        return player.state.artworkURL
    }

    var body: some View {
        let state = player.state
        let resume = music.resumeSong
        let artwork = artwork
        HStack(spacing: 0) {
            Button { screens.showPlayer = true } label: {
                HStack(spacing: 8) {
                    Artwork(url: artwork, size: 40, corner: 4)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(music.shownTitle)
                            .font(.footnote.bold()).lineLimit(1)
                        if let resume {
                            Text(resume.artist.isEmpty ? "Resume" : "Resume · \(resume.artist)").font(.caption).foregroundStyle(Color.onTile).lineLimit(1)
                        } else if !music.shownArtist.isEmpty, !state.adShowing {
                            Text(music.shownArtist).font(.caption).foregroundStyle(Color.onTile).lineLimit(1)
                        }
                    }
                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
            }
            .accessibilityHint("Opens the player")
            .accessibilityAction(named: "Previous song") { music.skipToPrevious() }
            .accessibilityAction(named: "Next song") { music.skipToNext() }
            OutputPicker(tint: .white).frame(width: 40, height: 44)
                .accessibilityLabel("Play on another device")
            if let item = music.nowPlayingItem {
                SavePlayingSong(item: item, font: .title2, savedTint: .white)
            }
            Button { music.playPause() } label: {
                Image(systemName: music.isPlaying ? "pause.fill" : "play.fill")
                    .font(.title3).frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .accessibilityLabel(music.isPlaying ? "Pause" : "Play")
        }
        .buttonStyle(.tap)
        .padding(.horizontal, 8)
        .frame(maxWidth: .infinity, minHeight: 56)
        .background {
            RoundedRectangle(cornerRadius: 8).fill(colors.card ?? Color.surface)
                .shadow(color: .black.opacity(0.4), radius: 8, y: 4)
                .accessibilityHidden(true)
        }
        .overlay(alignment: .bottom) { progress(state) }
        // The song's colours, for this bar and the player.
        .task(id: [artwork?.absoluteString ?? "", resume?.title ?? state.title]) {
            await colors.update(artwork, name: resume?.title ?? state.title)
        }
        .contentShape(Rectangle())
        // Long-press for the song's menu (like, add to playlist, go to album…) without opening the player.
        .holdOptions(OptionHead(music.shownTitle, detail: music.shownArtist, cover: artwork)) {
            if music.resumeSong == nil {
                Button("Next song", systemImage: "forward.end") { music.skipToNext() }
                Button("Previous song", systemImage: "backward.end") { music.skipToPrevious() }
            }
            Button("Open queue", systemImage: "list.bullet") { screens.openQueue() }
            if !state.adShowing, let item = music.nowPlayingItem { ItemActions(item: item) }
        }
        // Swipe left for the next song, right for the previous one; a short swipe does nothing.
        .gesture(
            DragGesture(minimumDistance: 30).onEnded { drag in
                guard music.resumeSong == nil, abs(drag.translation.width) > 60,
                      abs(drag.translation.width) > abs(drag.translation.height) * 2 else { return }
                if drag.translation.width < 0 { music.skipToNext() } else { music.swipeToPrevious() }
                swipes += 1
            }
        )
        .sensoryFeedback(.selection, trigger: swipes)
    }

    /// A thin line showing how far into the song it is.
    private func progress(_ state: PlaybackState) -> some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            GeometryReader { geometry in
                let fraction = state.duration > 0 ? min(player.position(at: context.date) / state.duration, 1) : 0
                Capsule().fill(Color.white.opacity(0.9)).frame(width: geometry.size.width * fraction, height: 2)
            }
            .frame(height: 2)
            .accessibilityHidden(true)
        }
        .padding(.horizontal, 8)
        .opacity(state.duration > 0 && !state.adShowing ? 1 : 0)
    }
}

/// The full and mini players use the same saved state, playlist editor and undo path.
struct SavePlayingSong: View {
    let item: MediaItem
    let font: Font
    /// The check's colour: teal, white on the mini player's painted bar.
    var savedTint = Color.appAccent
    @Environment(LibraryStore.self) private var library
    @Environment(SongActions.self) private var actions
    @State private var taps = 0

    var body: some View {
        let membership = SongMembership(item, in: library.library)
        Button {
            if membership.saved {
                actions.saving = item
            } else {
                library.saveToLikes(item)
                taps += 1
            }
        } label: {
            Image(systemName: membership.saved ? "checkmark.circle.fill" : "plus.circle")
                .font(font).frame(width: 44, height: 44)
                .contentShape(Rectangle())
                .foregroundStyle(membership.saved ? savedTint : Color.primary)
        }
        .buttonStyle(.tap)
        .accessibilityLabel(membership.saved ? "Edit saved playlists" : "Save to Liked songs")
        .sensoryFeedback(.impact(weight: .light), trigger: taps)
    }
}

/// Keep the three native navigation stacks, with the player and tab labels over the page, which
/// fades out behind them. It tells the pages its height, so their last row stops above it
/// (`aboveDock`). A second tap routes through the same reset as before.
struct ListeningDock: View {
    @Environment(AppScreens.self) private var screens

    var body: some View {
        VStack(spacing: 4) {
            MiniPlayer().padding(.horizontal, 8)
            HStack(spacing: 0) {
                tab(.home, "Home", screens.tab == .home ? "house.fill" : "house")
                tab(.search, "Search", "magnifyingglass")
                tab(.library, "Your Library", screens.tab == .library ? "books.vertical.fill" : "books.vertical")
                create
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Tabs")
        }
        .padding(.top, 4)
        // Taps between the buttons stay here instead of reaching the page behind.
        .background { Color.clear.contentShape(Rectangle()).onTapGesture {}.accessibilityHidden(true) }
        .background {
            VStack(spacing: 0) {
                LinearGradient(stops: [
                    .init(color: Color.appPage.opacity(0), location: 0),
                    .init(color: Color.appPage.opacity(0.91), location: 0.61),
                    .init(color: Color.appPage, location: 1),
                ], startPoint: .top, endPoint: .bottom)
                    .frame(height: 92)
                Color.appPage
            }
            .padding(.top, -Self.fade)
            .ignoresSafeArea(edges: .bottom)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { screens.dockHeight = $0 }
    }

    /// Create (Spotify's fourth button): a plus that turns into a cross while its card is open.
    private var create: some View {
        Button {
            withAnimation(.snappy(duration: 0.25)) { screens.showCreate.toggle() }
        } label: {
            VStack(spacing: 3) {
                Image(systemName: "plus").font(.title3)
                    .rotationEffect(.degrees(screens.showCreate ? 45 : 0))
                    .foregroundStyle(screens.showCreate ? Color.black : Color.white.opacity(0.68))
                    .padding(screens.showCreate ? 3 : 0)
                    .background { if screens.showCreate { Circle().fill(Color.white) } }
                    .frame(height: 24)
                Text("Create").font(.caption2.weight(.medium))
            }
            .frame(maxWidth: .infinity, minHeight: 48)
            .contentShape(Rectangle())
        }
        .buttonStyle(.tap)
        .foregroundStyle(Color.white.opacity(0.68))
        .accessibilityLabel(screens.showCreate ? "Close Create" : "Create")
    }

    /// How far above the player the page starts to fade.
    private static let fade: CGFloat = 30

    private func tab(_ tab: AppScreens.Tab, _ title: String, _ icon: String) -> some View {
        Button { screens.select(tab) } label: {
            VStack(spacing: 3) {
                Image(systemName: icon).font(.system(size: 21, weight: screens.tab == tab ? .bold : .regular)).frame(height: 24)
                Text(title).font(.caption2.weight(.medium)).multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity, minHeight: 48)
            .contentShape(Rectangle())
        }
        .buttonStyle(.tap)
        .foregroundStyle(screens.tab == tab ? Color.white : Color.white.opacity(0.68))
        .accessibilityAddTraits(screens.tab == tab ? .isSelected : [])
    }
}

extension View {
    /// Ends a tab's page above the player and tabs, which lie over it. Set on each page: an inset
    /// around the tabs does not reach the scroll views inside their navigation stacks.
    func aboveDock() -> some View { modifier(AboveDock()) }
}

private struct AboveDock: ViewModifier {
    @Environment(AppScreens.self) private var screens

    func body(content: Content) -> some View {
        content.safeAreaPadding(.bottom, screens.dockHeight + 8)
    }
}
