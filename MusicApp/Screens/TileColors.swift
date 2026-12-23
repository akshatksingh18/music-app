import MusicCore
import SwiftUI
import UIKit

extension Color {
    /// The vivid colour of a hue (`TileColor`), dark enough for white text.
    static func tile(_ hue: Double, darker: Double = 0) -> Color {
        let color = TileColor.paint(hue, darker: darker)
        return Color(red: color.red, green: color.green, blue: color.blue)
    }

    /// An unpicked chip, see-through so the page's colour shows.
    static let chip = Color.white.opacity(0.14)
    /// Small text on a painted tile or page top.
    static let onTile = Color.white.opacity(0.82)
}

/// The hues of the three tabs' tops, and of the lists and shortcuts without artwork of their own.
enum TileHue {
    static let home = 205.0
    static let search = 8.0
    static let library = 256.0
    static let liked = 256.0
}

/// A tile's fill: its hue, turning slightly towards the bottom corner.
struct TilePaint: View {
    let hue: Double

    var body: some View {
        LinearGradient(colors: [.tile(hue), .tile(hue - 24, darker: 0.07)], startPoint: .topLeading, endPoint: .bottomTrailing)
            .accessibilityHidden(true)
    }
}

/// The hues of covers already looked at, worked out on the phone from the artwork.
@MainActor
enum CoverHues {
    private static var known: [URL: Double?] = [:]

    /// The hue if the cover was looked at and is not grey.
    static func cached(_ url: URL) -> Double? {
        if let hue = known[url] { return hue }
        return nil
    }

    /// The cover's hue; nil for a grey one, or one that did not load.
    static func hue(_ url: URL) async -> Double? {
        if let hue = known[url] { return hue }
        guard let image = await ArtworkLoader.shared.image(url, pixels: 128) else { return nil }
        let found = await Self.hue(of: image)
        known.updateValue(found, forKey: url)
        return found
    }

    static func hue(of image: UIImage) async -> Double? {
        await Task.detached(priority: .userInitiated) { image.tileHue }.value
    }
}

/// A tile's fill in the colour of its own cover (or `photo`); a grey cover gets the name's colour.
struct CoverPaint: View {
    let url: URL?
    var photo: Data?
    let name: String
    @State private var hue: Double?

    var body: some View {
        let ready = photo == nil ? url.flatMap { CoverHues.cached($0) } : nil
        TilePaint(hue: hue ?? ready ?? TileColor.hue(for: name))
            .task(id: "\(url?.absoluteString ?? "")|\(photo?.count ?? 0)") {
                if let photo {
                    guard let image = UIImage(data: photo) else { return }
                    hue = await CoverHues.hue(of: image)
                } else if let url {
                    let found = await CoverHues.hue(url)
                    guard !Task.isCancelled else { return }
                    hue = found
                } else {
                    hue = nil
                }
            }
    }
}

extension View {
    /// On a tab's scrolling content: its top in the tab's colour, fading to the page.
    func pageWash(_ hue: Double) -> some View {
        background(alignment: .top) {
            let color = Color.tile(hue)
            VStack(spacing: 0) {
                // Behind the status bar, and what a pull down shows.
                color.frame(height: 600)
                LinearGradient(stops: [
                    .init(color: color, location: 0),
                    .init(color: color.opacity(0.35), location: 0.49),
                    .init(color: color.opacity(0), location: 1),
                ], startPoint: .top, endPoint: .bottom)
                    .frame(height: 430)
            }
            .offset(y: -660)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}

/// A sideways shelf that slides to both screen edges and starts on the page's margin. For pages
/// with a 16-point margin.
struct SideShelf<Content: View>: View {
    var spacing: CGFloat = 12
    @ViewBuilder var content: () -> Content

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .top, spacing: spacing) { content() }
        }
        .contentMargins(.horizontal, 16, for: .scrollContent)
        .padding(.horizontal, -16)
    }
}

/// A filter chip: teal when picked, else see-through.
struct FilterChip: View {
    let title: String
    let picked: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, 14)
                .frame(minHeight: 34)
                .background(picked ? Color.appAccent : Color.chip, in: Capsule())
                .foregroundStyle(picked ? Color.black : Color.white)
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(picked ? .isSelected : [])
    }
}

/// Artists to narrow a list to, one at a time; tapping the picked one shows every song again.
/// Nothing for fewer than two artists, unless one is picked.
struct ArtistChips: View {
    let names: [String]
    @Binding var picked: String?

    var body: some View {
        if names.count > 1 || picked != nil {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(shown, id: \.self) { name in
                        FilterChip(title: name, picked: picked == name) { picked = picked == name ? nil : name }
                    }
                }
            }
        }
    }

    /// The picked artist stays to be tapped off, also after their songs were removed.
    private var shown: [String] {
        guard let picked, !names.contains(picked) else { return names }
        return [picked] + names
    }
}

extension UIImage {
    /// The hue covering most of the image (`TileColor`), from a 24 by 24 copy of it.
    var tileHue: Double? {
        guard let cgImage else { return nil }
        let side = 24
        var pixels = [UInt8](repeating: 0, count: side * side * 4)
        let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(
                data: buffer.baseAddress, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            context.interpolationQuality = .medium
            context.draw(cgImage, in: CGRect(x: 0, y: 0, width: side, height: side))
            return true
        }
        return drawn ? TileColor.hue(rgba: pixels) : nil
    }
}
