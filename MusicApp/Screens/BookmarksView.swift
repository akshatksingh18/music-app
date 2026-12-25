import MusicCore
import SwiftUI

/// Library → Bookmarks: moments saved from the player's menu, newest first. A row plays the
/// song from its moment; swiping deletes (with Undo); a long press shares a link from the moment.
struct BookmarksView: View {
    @Environment(MusicService.self) private var music
    @Environment(LibraryStore.self) private var library

    var body: some View {
        List {
            PageRows {
                ForEach(library.library.bookmarks) { bookmark in
                    let time = formatTime(bookmark.position)
                    HStack {
                        ItemRow(item: bookmark.item, holdOpensMenu: false) { music.play(bookmark: bookmark) }
                        Text(time)
                            .font(.footnote.monospacedDigit())
                            .foregroundStyle(Color.appAccent)
                            .accessibilityLabel("from \(time)")
                    }
                    .swipeActions {
                        Button("Delete", systemImage: "trash", role: .destructive) { library.deleteBookmark(bookmark) }
                    }
                    .holdOptions(OptionHead(bookmark.item)) {
                        Button("Play from \(time)", systemImage: "play.fill") { music.play(bookmark: bookmark) }
                        if let link = bookmark.item.shareLink(at: bookmark.position) {
                            ShareLink(item: link) { Label("Share from \(time)", systemImage: "square.and.arrow.up") }.optionShare()
                        }
                        Button("Delete", systemImage: "trash", role: .destructive) { library.deleteBookmark(bookmark) }
                    }
                }
            }
        }
        .listStyle(.plain)
        .navigationTitle("Bookmarks")
        .overlay {
            if library.library.bookmarks.isEmpty {
                ContentUnavailableView("No bookmarks", systemImage: "bookmark",
                                       description: Text("The player's menu bookmarks the moment a song is at."))
            }
        }
    }
}
