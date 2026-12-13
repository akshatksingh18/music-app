import MusicCore
import SwiftUI

/// Fades a dark shade of the page's artwork in from the top (Apple Music's artwork-coloured
/// album and playlist pages); grey or black artwork leaves the page plain. Made on the phone
/// from the artwork already loaded.
private struct ArtworkTintBackground: ViewModifier {
    let url: URL?
    @State private var tint: Color?

    func body(content: Content) -> some View {
        content
            .background(alignment: .top) {
                if let tint {
                    LinearGradient(colors: [tint, tint.opacity(0)], startPoint: .top, endPoint: .bottom)
                        .frame(height: 480)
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
