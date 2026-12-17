import CoreImage
import MusicCore
import SwiftUI
import UIKit

/// Fades a shade of the page's artwork in from the top, held strong behind the header before it
/// fades (Spotify's artwork-coloured album and playlist pages); grey or black artwork leaves the
/// page plain. Made on the phone from the artwork already loaded.
private struct ArtworkTintBackground: ViewModifier {
    let url: URL?
    @State private var tint: Color?

    func body(content: Content) -> some View {
        content
            .background(alignment: .top) {
                if let tint {
                    LinearGradient(stops: [
                        .init(color: tint, location: 0),
                        .init(color: tint.opacity(0.7), location: 0.45),
                        .init(color: tint.opacity(0), location: 1),
                    ], startPoint: .top, endPoint: .bottom)
                        .frame(height: 580)
                        .ignoresSafeArea(edges: .top)
                        .accessibilityHidden(true)
                }
            }
            .animation(.easeIn(duration: 0.4), value: tint)
            .task(id: url) {
                tint = nil
                guard let url, let image = await ArtworkLoader.shared.image(url, pixels: 600),
                      let color = image.averageColor,
                      let shade = ArtworkTint.pageColor(red: color.red, green: color.green, blue: color.blue) else { return }
                tint = Color(red: shade.red, green: shade.green, blue: shade.blue)
            }
    }
}

extension View {
    /// The page's top fades in from its artwork's colour.
    func artworkTint(_ url: URL?) -> some View {
        modifier(ArtworkTintBackground(url: url))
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
