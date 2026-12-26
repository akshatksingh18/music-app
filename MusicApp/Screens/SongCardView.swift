import MusicCore
import SwiftUI
import UIKit

/// Share as picture (every song's, list's and artist's menu): a card with the cover, title and
/// artist on a dark shade of the cover's colour, for a story or a chat. Made on the phone;
/// nothing is sent until Akshat shares it.
struct SongCardView: View {
    let item: MediaItem
    @Environment(LibraryStore.self) private var library
    @State private var artwork: UIImage?
    @State private var background = Color(red: 0, green: 0.16, blue: 0.16)
    /// The card as an image, once its cover loaded (or has none).
    @State private var picture: UIImage?

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                card
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Card preview: \(item.title), \(line)")
                if let picture {
                    let image = Image(uiImage: picture)
                    ShareLink(item: image, preview: SharePreview(item.title, image: image)) {
                        Label("Share picture", systemImage: "square.and.arrow.up")
                            .fontWeight(.semibold)
                            .padding(.horizontal, 12)
                    }
                    .mainButton()
                    .foregroundStyle(.black)
                } else {
                    ProgressView()
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
        }
        .navigationTitle("Share as picture")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: item.id) { await prepare() }
    }

    private var card: SongCard {
        SongCard(title: item.title, artist: line, artwork: artwork, background: background, circle: item.kind == .artist)
    }

    /// Under the title: whose it is, or how long a phone playlist is.
    private var line: String {
        if let id = item.phonePlaylistId, let playlist = library.playlist(id) { return "Playlist • " + MusicService.songs(playlist.items.count) }
        if item.kind == .artist { return "Artist" }
        if item.kind == .album, !item.artist.isEmpty { return "Album • " + item.artist }
        return item.artist.isEmpty ? item.subtitle : item.artist
    }

    /// The item's artwork; a phone playlist's photo or its four artworks, and Liked songs' heart.
    private func cover() async -> UIImage? {
        if item.browseId == LocalLibrary.likedListId {
            let renderer = ImageRenderer(content: LikedCover(size: SongCard.cover, corner: 0))
            renderer.scale = 3
            return renderer.uiImage
        }
        guard let id = item.phonePlaylistId, let playlist = library.playlist(id) else {
            // Offline only the picture seen before may be there.
            if let large = await load(item.artwork(size: 1000)) { return large }
            return await load(item.thumbnail)
        }
        if let photo = playlist.cover.flatMap(UIImage.init(data:)) { return photo }
        let art = PlaylistCover.artworks(of: playlist.items, large: true)
        guard art.count == 4 else { return await load(art.first) }
        var images: [UIImage?] = []
        for url in art { images.append(await load(url)) }
        return UIGraphicsImageRenderer(size: CGSize(width: 1000, height: 1000)).image { _ in
            for (index, image) in images.enumerated() {
                image?.draw(in: CGRect(x: index % 2 * 500, y: index / 2 * 500, width: 500, height: 500))
            }
        }
    }

    private func load(_ url: URL?) async -> UIImage? {
        guard let url else { return nil }
        return await ArtworkLoader.shared.image(url, pixels: 1000)
    }

    private func prepare() async {
        if let image = await cover() {
            artwork = image
            if let color = image.averageColor {
                let shade = LyricsShare.cardColor(red: color.red, green: color.green, blue: color.blue)
                background = Color(red: shade.red, green: shade.green, blue: shade.blue)
            }
        }
        let renderer = ImageRenderer(content: card.environment(\.colorScheme, .dark))
        renderer.scale = 3
        picture = renderer.uiImage
    }
}

/// The card shared: the cover large, the title and artist below.
struct SongCard: View {
    let title: String
    let artist: String
    let artwork: UIImage?
    let background: Color
    var circle = false

    static let width: CGFloat = 330
    static let cover: CGFloat = 286

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Group {
                if let artwork {
                    Image(uiImage: artwork).resizable().scaledToFill()
                } else {
                    Rectangle().fill(Color.white.opacity(0.12))
                        .overlay(Image(systemName: "music.note").font(.system(size: 80)).foregroundStyle(.white.opacity(0.6)))
                }
            }
            .frame(width: Self.cover, height: Self.cover)
            .clipShape(circle ? AnyShape(Circle()) : AnyShape(RoundedRectangle(cornerRadius: 10)))
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.system(size: 24, weight: .bold)).lineLimit(2).minimumScaleFactor(0.6)
                Text(artist).font(.system(size: 17, weight: .medium)).opacity(0.75).lineLimit(1)
            }
        }
        .foregroundStyle(.white)
        .padding(22)
        .frame(width: Self.width, alignment: .leading)
        .background(background, in: RoundedRectangle(cornerRadius: 20))
    }
}
