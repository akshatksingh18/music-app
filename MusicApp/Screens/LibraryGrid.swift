import MusicCore
import SwiftUI

/// Library's grid view (Apple Music's): three covers to a row.
enum LibraryGrid {
    static let columns = Array(repeating: GridItem(.flexible(), spacing: 12, alignment: .top), count: 3)

    /// An item's artwork, sharper for a grid cover than a row's.
    static func cover(_ item: MediaItem, _ side: CGFloat) -> URL? {
        side > 70 ? item.artwork(size: 360) : item.thumbnail
    }
}

/// A Library entry: a row, or with `side` a grid tile (the cover that wide, the title and a
/// line under it; centred for round artist pictures).
struct LibraryEntry<Cover: View>: View {
    let title: String
    let subtitle: String
    var side: CGFloat?
    var centered = false
    var pinned = false
    /// The list behind it, for the teal name while it plays and the mark once it is downloaded.
    var source: PlaySource?
    @ViewBuilder var cover: (CGFloat) -> Cover

    var body: some View {
        if let side {
            VStack(alignment: centered ? .center : .leading, spacing: 2) {
                cover(side)
                    .accessibilityHidden(true)
                    .padding(.bottom, 6)
                PlayingTitle(title, source: source).font(.footnote.weight(.semibold)).lineLimit(1)
                HStack(spacing: 4) {
                    ListDownloadMark(listId: source?.list?.browseId)
                    Text(subtitle).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: centered ? .center : .leading)
            .contentShape(Rectangle())
        } else {
            LibraryRow(title: title, subtitle: subtitle, pinned: pinned, source: source) { cover(64) }
        }
    }
}

struct LibraryRow<Icon: View>: View {
    let title: String
    let subtitle: String
    /// Shows the teal pin before the line under the title.
    var pinned = false
    var source: PlaySource?
    @ViewBuilder var icon: () -> Icon

    var body: some View {
        HStack(spacing: 12) {
            icon().accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                PlayingTitle(title, source: source).lineLimit(1)
                HStack(spacing: 5) {
                    if pinned {
                        Image(systemName: "pin.fill").font(.caption2).rotationEffect(.degrees(45))
                            .foregroundStyle(Color.appAccent).accessibilityLabel("Pinned")
                    }
                    ListDownloadMark(listId: source?.list?.browseId)
                    Text(subtitle).font(.footnote).foregroundStyle(.secondary).lineLimit(1)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 8)
        .contentShape(Rectangle())
    }
}

/// A Library row's square for a symbol (64 points, larger as a grid cover): grey, or teal with a
/// white symbol when filled.
struct IconTile: View {
    let systemName: String
    var filled = false
    var tint: Color = .primary
    var size: CGFloat = 64

    var body: some View {
        Image(systemName: systemName)
            .font(size > 70 ? .system(size: size * 0.32) : .title3)
            .foregroundStyle(filled ? Color.white : tint)
            .frame(width: size, height: size)
            .background(filled ? Color.appAccent : Color.surfaceRaised, in: RoundedRectangle(cornerRadius: 4))
    }
}
