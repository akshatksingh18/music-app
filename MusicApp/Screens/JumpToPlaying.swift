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
    func jumpsToPlaying(_ row: AnyHashable?) -> some View {
        modifier(JumpToPlaying(row: row))
    }

    /// A row such a list keeps track of.
    func tracksInView(_ row: AnyHashable) -> some View { modifier(TrackedRow(row: row)) }
}

private struct JumpToPlaying: ViewModifier {
    let row: AnyHashable?
    @State private var rows = RowsInView()

    func body(content: Content) -> some View {
        ScrollViewReader { proxy in
            content.environment(rows).overlay(alignment: .bottomTrailing) {
                if let row, !rows.showsPlaying {
                    Button("Go to the song playing", systemImage: "waveform") {
                        withAnimation(.easeInOut(duration: 0.35)) { proxy.scrollTo(row, anchor: .center) }
                    }
                    .labelStyle(.iconOnly)
                    .font(.headline)
                    .foregroundStyle(Color.appAccent)
                    .frame(width: 44, height: 44)
                    .background(Color.surface, in: Circle())
                    .shadow(color: .black.opacity(0.5), radius: 8, y: 3)
                    .buttonStyle(.tap)
                    .padding(.trailing, 16)
                    .padding(.bottom, 8)
                    .transition(.opacity)
                }
            }
        }
        .onChange(of: row, initial: true) { _, now in rows.follow(now) }
        .animation(.easeOut(duration: 0.2), value: rows.showsPlaying)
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
