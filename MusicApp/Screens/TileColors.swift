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
    static let chip = Color.white.opacity(0.12)
    /// Small text on a painted tile.
    static let onTile = Color.white.opacity(0.82)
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

/// A tile's fill in the colour of its own cover; a grey cover gets the name's colour.
struct CoverPaint: View {
    let url: URL?
    let name: String
    @State private var hue: Double?

    var body: some View {
        TilePaint(hue: hue ?? url.flatMap { CoverHues.cached($0) } ?? TileColor.hue(for: name))
            .task(id: url) {
                guard let url else {
                    hue = nil
                    return
                }
                let found = await CoverHues.hue(url)
                guard !Task.isCancelled else { return }
                hue = found
            }
    }
}

/// A sideways shelf that slides to both screen edges and starts on the page's margin. For pages
/// with a 16-point margin.
struct SideShelf<Content: View>: View {
    var spacing: CGFloat = 12
    /// The `id` of the item to bring fully into view when it changes, such as the picked chip.
    var showing: (any Hashable)?
    @ViewBuilder var content: () -> Content

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: spacing) { content() }
            }
            .contentMargins(.horizontal, 16, for: .scrollContent)
            .padding(.horizontal, -16)
            .onChange(of: showing.map { AnyHashable($0) }) {
                guard let showing else { return }
                // Once a picked chip has its new width: it grows by its cross.
                Task { @MainActor in
                    withAnimation(.snappy(duration: 0.25)) { scroll(proxy, to: showing) }
                }
            }
        }
    }

    /// The scroll finds an `id` by its own type, never as an `AnyHashable`.
    private func scroll(_ proxy: ScrollViewProxy, to id: some Hashable) {
        proxy.scrollTo(id, anchor: .center)
    }
}

/// A filter chip: teal when picked, else see-through.
struct FilterChip: View {
    let title: String
    let picked: Bool
    /// A picked chip that another tap clears shows a small cross.
    var clears = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if picked, clears { Image(systemName: "xmark").font(.caption2.bold()).accessibilityHidden(true) }
                Text(title).font(.footnote.weight(.medium)).lineLimit(1).fixedSize()
            }
                .padding(.horizontal, 13)
                .frame(minHeight: 32)
                .background(picked ? Color.appAccent : Color.chip, in: Capsule())
                .foregroundStyle(picked ? Color.black : Color.white)
                .contentShape(Capsule())
        }
        .buttonStyle(.tap)
        .accessibilityAddTraits(picked ? .isSelected : [])
    }
}

/// A chip's looks for a button or menu that does something (Add, Edit, Sort).
struct ActionChip: View {
    let title: String
    let icon: String

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: icon).font(.caption.bold()).accessibilityHidden(true)
            Text(title).font(.footnote.weight(.medium)).lineLimit(1).fixedSize()
        }
        .padding(.horizontal, 12)
        .frame(minHeight: 32)
        .background(Color.chip, in: Capsule())
        .foregroundStyle(Color.white)
        .contentShape(Capsule().inset(by: -6))
    }
}

/// Artists to narrow a list to, one at a time; tapping the picked one shows every song again.
/// Nothing for fewer than two artists, unless one is picked.
struct ArtistChips: View {
    let names: [String]
    @Binding var picked: String?

    var body: some View {
        if names.count > 1 || picked != nil {
            SideShelf(spacing: 8, showing: picked) { ArtistChipItems(names: names, picked: $picked) }
        }
    }
}

/// The chips alone, for a row that has others too.
struct ArtistChipItems: View {
    let names: [String]
    @Binding var picked: String?

    var body: some View {
        if names.count > 1 || picked != nil {
            ForEach(shown, id: \.self) { name in
                FilterChip(title: name, picked: picked == name, clears: true) { picked = picked == name ? nil : name }
                    .id(name)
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
