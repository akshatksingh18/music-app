import MusicCore
import SwiftUI
import UIKit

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
    @AppStorage(LibraryView.hiddenKey) private var hiddenRows = ""
    @State private var drag: CGFloat = 0

    var body: some View {
        ZStack(alignment: .leading) {
            Color.black.opacity(0.6 * (1 - screens.drawerPull)).ignoresSafeArea()
                .onTapGesture { close() }
                .accessibilityLabel("Close menu")
                .accessibilityAddTraits(.isButton)
                .transition(.opacity)
            panel
                .padding(.trailing, 39)
                .offset(x: drag)
                .visualEffect { [pull = screens.drawerPull] panel, frame in panel.offset(x: -frame.size.width * pull) }
                .transition(.move(edge: .leading))
        }
        .gesture(
            DragGesture(minimumDistance: 15)
                .onChanged { drag = min(0, $0.translation.width) }
                .onEnded { swipe in
                    if swipe.translation.width < -80 || swipe.predictedEndTranslation.width < -160 {
                        close()
                    } else {
                        withAnimation(.snappy(duration: 0.2)) { drag = 0 }
                    }
                }
        )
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

private struct DrawerPull: ViewModifier {
    @Environment(AppScreens.self) private var screens

    func body(content: Content) -> some View {
        content.gesture(RightwardPan { state, moved, speed in
            switch state {
            case .began:
                screens.drawerPull = 1
                screens.showDrawer = true
            case .changed:
                screens.drawerPull = 1 - min(max(moved, 0), 1)
            case .ended where moved > 0.25 && speed > -0.5 || speed > 0.8:
                withAnimation(.snappy(duration: 0.24)) { screens.drawerPull = 0 }
            default:
                withAnimation(.snappy(duration: 0.2)) { screens.drawerPull = 1 } completion: {
                    // Unless another swipe has caught it since.
                    guard screens.drawerPull == 1 else { return }
                    screens.showDrawer = false
                    screens.drawerPull = 0
                }
            }
        })
    }
}

/// A one-finger drag that starts to the right, told in screen widths. Up, down and left stay the
/// page's, and a row of cards scrolled along goes back first.
private struct RightwardPan: UIGestureRecognizerRepresentable {
    let onChange: (UIGestureRecognizer.State, CGFloat, CGFloat) -> Void

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let pan = UIPanGestureRecognizer()
        pan.maximumNumberOfTouches = 1
        pan.delegate = context.coordinator
        return pan
    }

    func handleUIGestureRecognizerAction(_ pan: UIPanGestureRecognizer, context: Context) {
        let width = max(pan.view?.window?.bounds.width ?? 0, 1)
        onChange(pan.state, pan.translation(in: nil).x / width, pan.velocity(in: nil).x / width)
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        func gestureRecognizerShouldBegin(_ gesture: UIGestureRecognizer) -> Bool {
            guard let pan = gesture as? UIPanGestureRecognizer, let window = pan.view?.window else { return false }
            let speed = pan.velocity(in: nil)
            guard speed.x > 0, speed.x > abs(speed.y) * 1.5 else { return false }
            var view = window.hitTest(pan.location(in: window), with: nil)
            while let under = view {
                if let scroll = under as? UIScrollView, scroll.contentSize.width > scroll.bounds.width + 1,
                   scroll.contentOffset.x > 1 - scroll.adjustedContentInset.left { return false }
                view = under.superview
            }
            return true
        }

        /// Scrolling waits to hear whether this drag is the drawer's.
        func gestureRecognizer(_ gesture: UIGestureRecognizer, shouldBeRequiredToFailBy other: UIGestureRecognizer) -> Bool {
            other is UIPanGestureRecognizer
        }
    }
}
