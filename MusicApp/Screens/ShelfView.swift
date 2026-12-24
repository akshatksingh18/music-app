import MusicCore
import SwiftUI

/// One shelf: rows for song lists (first four and Play all), cards for everything else.
struct ShelfView: View {
    let shelf: Shelf
    @Environment(MusicService.self) private var music
    @Environment(AppScreens.self) private var screens

    var body: some View {
        if shelf.style == .rows {
            header {
                HStack(spacing: 16) {
                    if shelf.more != nil || shelf.items.count > 4 {
                        Button("Show all") { screens.openAll(shelf) }
                    }
                    Button("Play all") { music.play(list: shelf.items, startingAt: 0, name: shelf.title) }
                }
            }
            ForEach(Array(shelf.items.prefix(4))) { item in
                ItemRow(item: item) { open(item) }
            }
        } else {
            header {
                if shelf.more != nil {
                    Button("Show all") { screens.openAll(shelf) }
                }
            }
            SideShelf {
                ForEach(shelf.items) { item in
                    ItemCard(item: item) { open(item) }
                }
            }
        }
    }

    /// Shelves about one artist or song have its picture and a small line over the name
    /// ("Similar to"), as Spotify's "For fans of" does.
    @ViewBuilder
    private func header<Trailing: View>(@ViewBuilder trailing: @escaping () -> Trailing) -> some View {
        if let line = shelf.strapline, shelf.picture != nil {
            HStack(spacing: 12) {
                Artwork(url: shelf.picture, size: 48, corner: 24, circle: true)
                VStack(alignment: .leading, spacing: 1) {
                    Text(line.prefix(1).uppercased() + line.dropFirst().lowercased()).font(.footnote).foregroundStyle(.secondary).lineLimit(1)
                    Text(shelf.title).font(.title2.bold()).lineLimit(1)
                }
                Spacer(minLength: 0)
                trailing().font(.footnote.bold()).foregroundStyle(.secondary)
            }
            .padding(.top, 32)
            .padding(.bottom, 12)
        } else {
            SectionHeader(title: shelf.title, trailing: trailing)
        }
    }

    private func open(_ item: MediaItem) {
        if item.isTrack, shelf.style == .rows, let index = shelf.items.firstIndex(of: item) {
            music.play(list: shelf.items, startingAt: index, name: shelf.title)
        } else {
            screens.openOrPlay(item, music)
        }
    }
}
