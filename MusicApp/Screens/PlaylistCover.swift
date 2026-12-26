import MusicCore
import SwiftUI
import UIKit

/// A playlist's cover: four different artworks in a square, or the first one.
struct PlaylistCover: View {
    let items: [MediaItem]
    /// The playlist's own photo, shown instead of the artworks.
    var cover: Data?
    let size: CGFloat
    var corner: CGFloat = 4

    /// Decoded covers, so lists do not decode the JPEG on every redraw.
    private static let decoded = NSCache<NSNumber, UIImage>()

    var body: some View {
        if let cover, let image = Self.image(cover) {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
                .frame(width: size, height: size)
                .clipShape(RoundedRectangle(cornerRadius: corner))
                .contentShape(Rectangle())
                .accessibilityHidden(true)
        } else {
            artworks
        }
    }

    private static func image(_ data: Data) -> UIImage? {
        let key = NSNumber(value: data.hashValue)
        if let image = decoded.object(forKey: key) { return image }
        guard let image = UIImage(data: data) else { return nil }
        decoded.setObject(image, forKey: key)
        return image
    }

    /// The first four different artworks.
    static func artworks(of items: [MediaItem], large: Bool) -> [URL] {
        var seen = Set<URL>()
        return Array(items.compactMap { large ? $0.artwork(size: 400) : $0.thumbnail }.filter { seen.insert($0).inserted }.prefix(4))
    }

    @ViewBuilder
    private var artworks: some View {
        // Big on the playlist's own page, so from bigger pictures.
        let art = Self.artworks(of: items, large: size > 120)
        if art.count == 4 {
            let half = size / 2
            VStack(spacing: 0) {
                HStack(spacing: 0) {
                    Artwork(url: art[0], size: half, corner: 0)
                    Artwork(url: art[1], size: half, corner: 0)
                }
                HStack(spacing: 0) {
                    Artwork(url: art[2], size: half, corner: 0)
                    Artwork(url: art[3], size: half, corner: 0)
                }
            }
            .frame(width: size, height: size)
            .clipShape(RoundedRectangle(cornerRadius: corner))
        } else {
            Artwork(url: art.first, size: size, corner: corner)
        }
    }
}
