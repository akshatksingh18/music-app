import MusicCore
import SwiftUI

/// Which rows of a long list are on the screen. Only whether the playing one is changes a view, so
/// scrolling redraws nothing.
@MainActor @Observable
final class RowsInView {
    @ObservationIgnored private var rows = Set<AnyHashable>()
    @ObservationIgnored private var playing: AnyHashable?
    private(set) var showsPlaying = false

    func set(_ row: AnyHashable, _ visible: Bool) {
        if visible { rows.insert(row) } else { rows.remove(row) }
        update()
    }

    func follow(_ row: AnyHashable?) {
        playing = row
        update()
    }

    private func update() {
        let shows = playing.map(rows.contains) ?? false
        if shows != showsPlaying { showsPlaying = shows }
    }
}

extension View {
    /// A list's round button that scrolls to the song playing, while its row is out of sight. `row`
    /// is that row's ID in the list; nil when the song is not in it.
    func jumpsToPlaying<ID: Hashable>(_ row: ID?) -> some View {
        modifier(JumpToPlaying(row: row))
    }

    /// A row such a list keeps track of.
    func tracksInView(_ row: AnyHashable) -> some View { modifier(TrackedRow(row: row)) }
}

/// Scrolls by the row's own ID: a list does not find one wrapped in `AnyHashable`.
private struct JumpToPlaying<ID: Hashable>: ViewModifier {
    let row: ID?
    @State private var rows = RowsInView()

    func body(content: Content) -> some View {
        let shows = row != nil && !rows.showsPlaying
        ScrollViewReader { proxy in
            content.environment(rows).overlay(alignment: .bottom) {
                Button {
                    guard let row else { return }
                    withAnimation(.easeInOut(duration: 0.35)) { proxy.scrollTo(row, anchor: .center) }
                } label: {
                    Label("Go to the song playing", systemImage: "waveform")
                        .labelStyle(.iconOnly)
                        .font(.headline)
                        .foregroundStyle(Color.appAccent)
                        .frame(width: 44, height: 44)
                        .background(Color.surface, in: Circle())
                        .shadow(color: .black.opacity(0.5), radius: 8, y: 3)
                }
                .buttonStyle(.tap)
                .padding(.bottom, 8)
                // Always there, only seen when needed: one that came and went with a transition
                // showed on the phone but let its taps through to the song behind.
                .opacity(shows ? 1 : 0)
                .allowsHitTesting(shows)
                .accessibilityHidden(!shows)
                .animation(.easeOut(duration: 0.2), value: shows)
            }
        }
        .onChange(of: row, initial: true) { _, now in rows.follow(now.map(AnyHashable.init)) }
    }
}

private struct TrackedRow: ViewModifier {
    let row: AnyHashable
    @Environment(RowsInView.self) private var rows: RowsInView?

    func body(content: Content) -> some View {
        content
            .onScrollVisibilityChange(threshold: 0.5) { rows?.set(row, $0) }
            .onDisappear { rows?.set(row, false) }
    }
}
