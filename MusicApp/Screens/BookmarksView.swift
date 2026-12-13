import MusicCore
import SwiftUI

/// Library → Bookmarks: moments saved from the player's menu, newest first. A row plays the
/// song from its moment; swiping deletes (with Undo); a long press shares a link from the moment.
struct BookmarksView: View {
    @Environment(MusicService.self) private var music
    @Environment(LibraryStore.self) private var library

    var body: some View {
        List {
            ForEach(library.library.bookmarks) { bookmark in
                HStack {
                    ItemRow(item: bookmark.item) { music.play(bookmark: bookmark) }
                    Text(formatTime(bookmark.position))
                        .font(.footnote.monospacedDigit())
                        .foregroundStyle(Color.appAccent)
                        .accessibilityLabel("from \(formatTime(bookmark.position))")
                }
                .swipeActions {
                    Button("Delete", systemImage: "trash", role: .destructive) { library.deleteBookmark(bookmark) }
                }
                .contextMenu {
                    Button("Play from \(formatTime(bookmark.position))", systemImage: "play.fill") { music.play(bookmark: bookmark) }
                    if let link = bookmark.item.shareLink(at: bookmark.position) {
                        ShareLink(item: link) { Label("Share from \(formatTime(bookmark.position))", systemImage: "square.and.arrow.up") }
                    }
                    Button("Delete", systemImage: "trash", role: .destructive) { library.deleteBookmark(bookmark) }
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
