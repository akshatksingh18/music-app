import MusicCore
import SwiftUI

extension Color {
    /// The page behind every tab: soft black (Spotify's #121212), not pure black.
    static let appPage = Color(red: 0x12 / 255, green: 0x12 / 255, blue: 0x12 / 255)
}

/// The playing song's colours, from its artwork (Spotify's way): the player and its lyrics card
/// use `card`, and so does the mini player.
@MainActor
@Observable
final class SongColors {
    /// A mid shade of the artwork (grey for grey artwork); nil with no artwork.
    private(set) var card: Color?
    @ObservationIgnored private var url: URL?
    @ObservationIgnored private var name = ""

    /// Takes the colours of the song's artwork; the old ones stay until the new are ready.
    func update(_ url: URL?, name: String) async {
        guard url != self.url || name != self.name else { return }
        self.url = url
        self.name = name
        guard let url else {
            card = nil
            return
        }
        guard let image = await ArtworkLoader.shared.image(url, pixels: 128), let average = image.averageColor,
              self.url == url else { return }
        let card = ArtworkTint.cardColor(red: average.red, green: average.green, blue: average.blue)
        withAnimation(.easeInOut(duration: 0.6)) {
            self.card = Color(red: card.red, green: card.green, blue: card.blue)
        }
    }
}

/// A plain list's rows as Spotify sets them: on the page itself (the system draws them pure black),
/// close together and with no lines between.
struct PageRows<Content: View>: View {
    @ViewBuilder var content: () -> Content

    var body: some View {
        Group { content() }
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
            .listRowInsets(EdgeInsets(top: 3, leading: 16, bottom: 3, trailing: 16))
    }
}

extension View {
    func appPage() -> some View {
        scrollContentBackground(.hidden)
            .containerBackground(Color.appPage, for: .navigation)
    }
}

struct SettingsButton: View {
    @Environment(AppScreens.self) private var screens

    var body: some View {
        Button {
            screens.settingsRequest = SettingsRequest()
        } label: {
            Image(systemName: "gearshape")
                .font(.title2)
                // On the page's left margin; the tap area reaches past it to 44 points.
                .frame(minWidth: 32, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle().inset(by: -6))
        }
        .buttonStyle(.tap)
        .accessibilityLabel("Settings")
    }
}

/// A tab's top row (Spotify's): the Settings gear, the title in bold, and its buttons.
struct TabHeader<Trailing: View>: View {
    let title: String
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        HStack(spacing: 12) {
            SettingsButton()
            Text(title).font(.title2.bold()).lineLimit(1)
            Spacer(minLength: 0)
            trailing().font(.title3).labelStyle(.iconOnly).buttonStyle(.tap)
        }
        .padding(.top, 6)
        .padding(.bottom, 12)
    }
}

/// Liked songs' cover everywhere (Spotify gives its list a cover of its own): a white heart on
/// indigo fading to teal.
struct LikedCover: View {
    var size: CGFloat = 56
    var corner: CGFloat = 5

    var body: some View {
        Image(systemName: "heart.fill")
            .font(.system(size: size * 0.38, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(
                LinearGradient(colors: [Color(red: 0.27, green: 0.2, blue: 0.75), Color.appAccent],
                               startPoint: .topLeading, endPoint: .bottomTrailing),
                in: RoundedRectangle(cornerRadius: corner)
            )
            .accessibilityHidden(true)
    }
}
