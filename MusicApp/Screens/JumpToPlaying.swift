import MusicCore
import SwiftUI

/// Which rows of a long list are on the screen. Only whether the playing one is changes a view, so
/// scrolling redraws nothing.
@MainActor @Observable
final class RowsInView {
    @ObservationIgnored private var rows = Set<AnyHashable>()
    @ObservationIgnored private var playing: AnyHashable?
    /// True until the page has put its rows up, so nothing flashes as it opens.
    private(set) var showsPlaying = true
    @ObservationIgnored private var started = false

    func set(_ row: AnyHashable, _ visible: Bool) {
        if visible { rows.insert(row); started = true } else { rows.remove(row) }
        update()
    }

    func follow(_ row: AnyHashable?) {
        playing = row
        update()
    }

    private func update() {
        guard started else { return }
        let shows = playing.map(rows.contains) ?? false
        if shows != showsPlaying { showsPlaying = shows }
    }
}

extension View {
    /// A button in a list page's bar that scrolls to the song playing, while its row is out of sight.
    /// `row` is that row's ID in the list; nil when the song is not in it. In the bar, since a button
    /// over such a page shows on the phone but loses its taps to the row behind.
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
        ScrollViewReader { proxy in
            content.environment(rows).toolbar {
                if let row, !rows.showsPlaying {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button("Go to the song playing", systemImage: "waveform") {
                            withAnimation(.easeInOut(duration: 0.35)) { proxy.scrollTo(row, anchor: .center) }
                        }
                        .tint(Color.appAccent)
                    }
                }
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
