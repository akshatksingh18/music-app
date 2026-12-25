import MusicCore
import SwiftUI

/// A row's ellipsis opens the same options as a long press.
struct SongMoreButton: View {
    let item: MediaItem
    @Environment(SongActions.self) private var actions

    var body: some View {
        Button { actions.options = item } label: {
            Image(systemName: "ellipsis").foregroundStyle(.secondary)
                .frame(width: 44, height: 44).contentShape(Rectangle())
        }
        .buttonStyle(.tap)
        .accessibilityLabel("More for \(item.title)")
    }
}

/// The options of a song, album, playlist or artist; `extra` adds the page's own after them.
struct SongOptions<Extra: View>: View {
    let item: MediaItem
    @ViewBuilder var extra: () -> Extra
    @Environment(LibraryStore.self) private var library

    var body: some View {
        // How often it played here (the 90 days of history kept).
        OptionSheet(head: OptionHead(item), note: PlayCount(of: item.videoId, in: library.library.history).line(now: Date())) {
            ItemActions(item: item)
            extra()
        }
    }
}
