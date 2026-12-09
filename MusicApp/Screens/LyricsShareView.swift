import CoreImage
import MusicCore
import SwiftUI
import UIKit

/// Share lyrics, Spotify-style: pick up to five lines in a row (the line being sung is picked
/// first) and share them as a card with the artwork, title and artist, on a dark shade of the
/// artwork's colour. Made on the phone; nothing is sent until Akshat shares it.
struct LyricsShareView: View {
    let lyrics: MusicService.SongLyrics
    let title: String
    let artist: String
    let artworkURL: URL?
    @Environment(PlayerController.self) private var player
    @Environment(\.dismiss) private var dismiss

    @State private var selection: ClosedRange<Int>?
    @State private var artwork: UIImage?
    @State private var background = Color(red: 0, green: 0.16, blue: 0.16)

    private var lines: [String] { LyricsShare.lines(synced: lyrics.synced, plain: lyrics.plain) }

    private var picked: [String] {
        let all = lines
        guard let selection, !all.isEmpty else { return [] }
        return Array(all[selection.clamped(to: 0...(all.count - 1))])
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                card
                    .scaleEffect(0.62)
                    .frame(height: LyricsCard.size.height * 0.62)
                    .padding(.vertical, 8)
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel("Card preview: \(picked.joined(separator: " "))")
                Text("Pick up to \(LyricsShare.maxLines) lines in a row")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(.bottom, 6)
                List {
                    ForEach(Array(lines.enumerated()), id: \.offset) { index, line in
                        let isPicked = selection?.contains(index) ?? false
                        Button {
                            selection = LyricsShare.toggle(index, in: selection)
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: isPicked ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(isPicked ? Color.appAccent : Color.secondary)
                                    .accessibilityHidden(true)
                                Text(line).foregroundStyle(isPicked ? Color.primary : Color.secondary)
                            }
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(isPicked ? .isSelected : [])
                    }
                }
                .listStyle(.plain)
            }
            .navigationTitle("Share lyrics")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .topBarTrailing) {
                    if let image = rendered() {
                        ShareLink(item: Image(uiImage: image), preview: SharePreview("\(title) lyrics", image: Image(uiImage: image))) {
                            Text("Share").bold()
                        }
                    }
                }
            }
        }
        .preferredColorScheme(.dark)
        .task {
            let count = lines.count
            selection = LyricsShare.initialSelection(synced: lyrics.synced, position: player.position(at: Date()), count: count)
            guard let artworkURL, let image = await ArtworkLoader.shared.image(artworkURL, pixels: 600) else { return }
            artwork = image
            if let color = image.averageColor {
                let shade = LyricsShare.cardColor(red: color.red, green: color.green, blue: color.blue)
                background = Color(red: shade.red, green: shade.green, blue: shade.blue)
            }
        }
    }

    private var card: LyricsCard {
        LyricsCard(lines: picked, title: title, artist: artist, artwork: artwork, background: background)
    }

    /// The card as an image at three times its size, or nil with no lines picked.
    private func rendered() -> UIImage? {
        guard !picked.isEmpty else { return nil }
        let renderer = ImageRenderer(content: card.environment(\.colorScheme, .dark))
        renderer.scale = 3
        return renderer.uiImage
    }
}

/// The card shared: artwork, title and artist on top, the picked lines large below.
struct LyricsCard: View {
    let lines: [String]
    let title: String
    let artist: String
    let artwork: UIImage?
    let background: Color

    static let size = CGSize(width: 360, height: 480)

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 12) {
                Group {
                    if let artwork {
                        Image(uiImage: artwork).resizable().scaledToFill()
                    } else {
                        Rectangle().fill(Color.white.opacity(0.12))
                            .overlay(Image(systemName: "music.note").foregroundStyle(.white.opacity(0.6)))
                    }
                }
                .frame(width: 48, height: 48)
                .clipShape(RoundedRectangle(cornerRadius: 6))
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.headline).lineLimit(1)
                    Text(artist).font(.subheadline).opacity(0.75).lineLimit(1)
                }
            }
            Text(lines.joined(separator: "\n"))
                .font(.system(size: 26, weight: .bold))
                .lineSpacing(4)
                .minimumScaleFactor(0.5)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .foregroundStyle(.white)
        .padding(24)
        .frame(width: Self.size.width, height: Self.size.height)
        .background(background, in: RoundedRectangle(cornerRadius: 20))
    }
}

extension UIImage {
    /// The image's average colour (0–1 components), from Core Image on the phone.
    var averageColor: (red: Double, green: Double, blue: Double)? {
        guard let input = CIImage(image: self),
              let filter = CIFilter(name: "CIAreaAverage", parameters: [kCIInputImageKey: input, kCIInputExtentKey: CIVector(cgRect: input.extent)]),
              let output = filter.outputImage else { return nil }
        var pixel = [UInt8](repeating: 0, count: 4)
        CIContext(options: [.workingColorSpace: NSNull()]).render(
            output, toBitmap: &pixel, rowBytes: 4, bounds: CGRect(x: 0, y: 0, width: 1, height: 1), format: .RGBA8, colorSpace: nil)
        return (Double(pixel[0]) / 255, Double(pixel[1]) / 255, Double(pixel[2]) / 255)
    }
}
