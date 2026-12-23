import MusicCore
import SwiftUI
import UIKit

/// Share as picture (a song's menu): the song as a card, its cover, title and artist on a dark
/// shade of the cover's colour, for a story or a chat. Made on the phone; nothing is sent until
/// Akshat shares it.
struct SongCardView: View {
    let item: MediaItem
    @State private var artwork: UIImage?
    @State private var background = Color(red: 0, green: 0.16, blue: 0.16)
    /// The card as an image, once its cover loaded (or has none).
    @State private var picture: UIImage?

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                card
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Card preview: \(item.title) by \(item.artist)")
                if let picture {
                    let image = Image(uiImage: picture)
                    ShareLink(item: image, preview: SharePreview(item.title, image: image)) {
                        Label("Share picture", systemImage: "square.and.arrow.up")
                            .fontWeight(.semibold)
                            .padding(.horizontal, 12)
                    }
                    .buttonStyle(.borderedProminent)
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
        SongCard(title: item.title, artist: item.artist.isEmpty ? item.subtitle : item.artist, artwork: artwork, background: background)
    }

    private func prepare() async {
        if let url = item.thumbnail, let image = await ArtworkLoader.shared.image(url, pixels: 1000) {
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

    static let size = CGSize(width: 330, height: 440)
    private static let cover: CGFloat = 286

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
            .clipShape(RoundedRectangle(cornerRadius: 10))
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.system(size: 24, weight: .bold)).lineLimit(2).minimumScaleFactor(0.6)
                Text(artist).font(.system(size: 17, weight: .medium)).opacity(0.75).lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(.white)
        .padding(22)
        .frame(width: Self.size.width, height: Self.size.height, alignment: .topLeading)
        .background(background, in: RoundedRectangle(cornerRadius: 20))
    }
}
