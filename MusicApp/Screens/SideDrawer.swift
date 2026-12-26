import MusicCore
import SwiftUI

/// The round picture at the top left of every tab (Spotify's); it opens the side drawer.
struct MenuButton: View {
    @Environment(AppScreens.self) private var screens

    var body: some View {
        Button {
            withAnimation(.snappy(duration: 0.28)) { screens.showDrawer = true }
        } label: {
            MePicture(size: 32)
                .frame(minWidth: 32, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle().inset(by: -6))
        }
        .buttonStyle(.tap)
        .accessibilityLabel("Menu")
        .accessibilityHint("Stats, history, downloads and Settings")
    }
}

/// A letter on a warm circle: the app keeps no picture or name of its listener.
struct MePicture: View {
    let size: CGFloat

    var body: some View {
        Text("M")
            .font(.system(size: size * 0.44, weight: .bold))
            .foregroundStyle(.black)
            .frame(width: size, height: size)
            .background(
                LinearGradient(colors: [Color(red: 0.95, green: 0.65, blue: 0.35), Color(red: 0.79, green: 0.36, blue: 0.55)],
                               startPoint: .topLeading, endPoint: .bottomTrailing),
                in: Circle()
            )
            .accessibilityHidden(true)
    }
}

/// The side drawer (Spotify's): the pages about the listener and Settings, one tap from any tab.
/// It lies over the whole app but a strip at the right; a tap there, or a swipe left, closes it.
/// A swipe right on a tab's main page pulls it out (`pullsDrawer`).
struct SideDrawer: View {
    @Environment(AppScreens.self) private var screens
    @Environment(LibraryStore.self) private var library
    @Environment(PlayerController.self) private var player
    @Environment(MusicService.self) private var music
    @AppStorage(LibraryView.hiddenKey) private var hiddenRows = ""
    @AppStorage(WhatsNewView.seenKey) private var seenReleases = ""

    var body: some View {
        ZStack(alignment: .leading) {
            Color.black.opacity(0.6 * (1 - screens.drawerPull)).ignoresSafeArea()
                .onTapGesture { close() }
                .accessibilityLabel("Close menu")
                .accessibilityAddTraits(.isButton)
                .transition(.opacity)
            panel
                .padding(.trailing, 39)
                .visualEffect { [pull = screens.drawerPull] panel, frame in panel.offset(x: -frame.size.width * pull) }
                .transition(.move(edge: .leading))
        }
        .gesture(DirectedPan(way: .left) { state, moved, speed in
            switch state {
            case .began, .changed: screens.drawerPull = min(max(moved, 0), 1)
            default: screens.settleDrawer(open: state != .ended || !(moved > 0.25 && speed > -0.5 || speed > 0.8))
            }
        })
        .accessibilityAction(.escape) { close() }
    }

    /// Songs and artists never played, snoozed, not suggested or kept private.
    private var hiddenCount: Int {
        let phone = library.library
        return phone.hidden.count + phone.hiddenArtists.count + phone.snoozed.count + phone.unsuggested.count
            + phone.unsuggestedArtists.count + phone.privateSongs.count
    }

    private var panel: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 12) {
                    MePicture(size: 48)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("My music").font(.title3.bold())
                        Text("On this phone").font(.footnote).foregroundStyle(.secondary)
                    }
                }
                .accessibilityElement(children: .combine)
                .padding(.bottom, 14)
                Divider().padding(.bottom, 8)
                let off = LibraryShortcut.hidden(in: hiddenRows)
                if !off.contains(.stats) { row("Your stats", "chart.bar", .stats) }
                row("What's new", "bell", .whatsNew, count: Releases.unseen(music.releases, seen: seenReleases.lines).count)
                row("Listening history", "clock.arrow.circlepath", .history)
                if !off.contains(.downloads) { row("Downloads", "arrow.down.circle", .downloads, count: player.downloads.songs.count) }
                if !off.contains(.listenLater) { row("Listen later", "clock", .later, count: library.library.later.count) }
                if !off.contains(.bookmarks) { row("Bookmarks", "bookmark", .bookmarks, count: library.library.bookmarks.count) }
                row("Wake-up alarm", "alarm", .settings("alarm"))
                Divider().padding(.vertical, 8)
                row("Hidden", "eye.slash", .hidden, count: hiddenCount)
                row("Recently deleted", "trash", .recentlyDeleted)
                row("Settings", "gearshape", .settings(""))
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)
            .padding(.bottom, 24)
        }
        .scrollBounceBehavior(.basedOnSize)
        .frame(maxWidth: .infinity)
        .background { Color(white: 0.1).ignoresSafeArea() }
    }

    private func row(_ title: String, _ icon: String, _ route: Route, count: Int = 0) -> some View {
        Button {
            close()
            screens.open(route)
        } label: {
            HStack(spacing: 16) {
                Image(systemName: icon).font(.title3).frame(width: 28).accessibilityHidden(true)
                Text(title).font(.body)
                Spacer(minLength: 0)
                if count > 0 { Text("\(count)").font(.footnote).foregroundStyle(.secondary) }
            }
            .frame(minHeight: 48)
            .contentShape(Rectangle())
        }
        .buttonStyle(.tap)
        // One name for VoiceOver and the screen test.
        .accessibilityLabel(title)
        .accessibilityValue(count > 0 ? "\(count)" : "")
    }

    private func close() {
        withAnimation(.snappy(duration: 0.24)) { screens.showDrawer = false }
    }
}

extension View {
    /// On a tab's main page: a swipe right pulls the side drawer out with the finger.
    func pullsDrawer() -> some View { modifier(DrawerPull()) }
}

private extension AppScreens {
    /// The finger let go of the drawer: it slides the rest of the way in or out.
    func settleDrawer(open: Bool) {
        withAnimation(.snappy(duration: 0.24)) { drawerPull = open ? 0 : 1 } completion: { [self] in
            // Unless another swipe has caught it since.
            guard drawerPull == 1 else { return }
            showDrawer = false
            drawerPull = 0
        }
    }
}

private struct DrawerPull: ViewModifier {
    @Environment(AppScreens.self) private var screens

    func body(content: Content) -> some View {
        content.gesture(DirectedPan(way: .right) { state, moved, speed in
            switch state {
            case .began:
                screens.drawerPull = 1
                screens.showDrawer = true
            case .changed:
                screens.drawerPull = 1 - min(max(moved, 0), 1)
            default:
                screens.settleDrawer(open: state == .ended && (moved > 0.25 && speed > -0.5 || speed > 0.8))
            }
        })
    }
}
