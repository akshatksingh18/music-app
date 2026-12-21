import MusicCore
import SwiftUI

extension Color {
    /// The page behind every tab: soft black (Spotify's #121212), not pure black.
    static let appPage = Color(red: 0x12 / 255, green: 0x12 / 255, blue: 0x12 / 255)
}

/// The playing song's colours, from its artwork (Spotify's way): the mini player, the player and
/// its lyrics card use `card`. The three main tabs stay neutral.
@MainActor
@Observable
final class SongColors {
    /// A mid shade of the artwork (grey for grey artwork); nil with no artwork.
    private(set) var card: Color?
    @ObservationIgnored private var url: URL?

    /// Takes the colours of `url`'s artwork; the old ones stay until the new are ready.
    func update(_ url: URL?) async {
        guard url != self.url else { return }
        self.url = url
        guard let url else {
            card = nil
            return
        }
        guard let image = await ArtworkLoader.shared.image(url, pixels: 120), let average = image.averageColor,
              self.url == url else { return }
        let card = ArtworkTint.cardColor(red: average.red, green: average.green, blue: average.blue)
        withAnimation(.easeInOut(duration: 0.6)) {
            self.card = Color(red: card.red, green: card.green, blue: card.blue)
        }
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
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Settings")
    }
}

/// A tab's top row (Spotify's): the Settings gear, the title in heavy type, and its buttons.
struct TabHeader<Trailing: View>: View {
    let title: String
    @ViewBuilder var trailing: () -> Trailing

    var body: some View {
        HStack(spacing: 12) {
            SettingsButton()
            Text(title).font(.title2.weight(.heavy)).lineLimit(1)
            Spacer(minLength: 0)
            trailing().font(.title3).labelStyle(.iconOnly).buttonStyle(.plain)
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
