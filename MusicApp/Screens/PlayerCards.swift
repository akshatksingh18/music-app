import MusicCore
import SwiftUI

/// Under the full player, scrolled to (Spotify's): the lyrics (unless they are open above), the
/// next songs and the artist.
struct PlayerCards: View {
    let item: MediaItem?
    let lyricsShown: Bool
    @Environment(MusicService.self) private var music
    @Environment(AppScreens.self) private var screens
    @Environment(SongColors.self) private var colors
    @State private var artist: ArtistPage?
    @State private var artistLoaded: String?

    var body: some View {
        VStack(spacing: 14) {
            if !lyricsShown, item?.videoId != nil {
                PlayerCard(title: "Lyrics", fill: colors.card) {
                    LyricsPanel(item: item).frame(height: 320)
                }
            }
            nextCard
            artistCard
        }
        .padding(.horizontal, 16)
    }

    @ViewBuilder
    private var nextCard: some View {
        let upcoming = music.upcoming(5)
        if !upcoming.isEmpty {
            PlayerCard(title: "Next in queue", actionTitle: "Open queue", action: { screens.showQueue = true }) {
                VStack(spacing: 10) {
                    ForEach(Array(upcoming.enumerated()), id: \.offset) { _, song in
                        Button { screens.showQueue = true } label: {
                            HStack(spacing: 12) {
                                Artwork(url: song.thumbnail, size: 44, corner: 4)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(song.title).font(.subheadline).lineLimit(1)
                                    Text(song.artist).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                                }
                                Spacer(minLength: 0)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityHint("Opens the queue")
                    }
                }
            }
        }
    }

    /// The artist's picture, audience and bio from their YouTube Music page; opens it.
    @ViewBuilder
    private var artistCard: some View {
        if let item, let artistId = item.artistId {
            let open = { screens.open(.artist(MediaItem(kind: .artist, title: item.artist, artist: item.artist, browseId: artistId))) }
            PlayerCard(title: "About the artist", actionTitle: "Open", action: open) {
                Button(action: open) {
                    HStack(spacing: 14) {
                        Artwork(url: MediaItem(kind: .artist, title: "", thumbnail: artist?.thumbnail).artwork(size: 200), size: 64, circle: true)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(artist?.name ?? item.artist).font(.headline).lineLimit(1)
                            if let detail = artist?.detail, !detail.isEmpty {
                                Text(detail).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                            }
                        }
                        Spacer(minLength: 0)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                if let about = artist?.about, !about.isEmpty {
                    Text(about).font(.footnote).foregroundStyle(.secondary).lineLimit(4)
                }
            }
            .task(id: artistId) {
                guard artistLoaded != artistId else { return }
                artist = nil
                let found = try? await music.artist(artistId)
                guard !Task.isCancelled else { return }
                artist = found
                if artist != nil { artistLoaded = artistId }
            }
        }
    }
}

/// One card under the player: a title, an optional action on the right, then its content.
struct PlayerCard<Content: View>: View {
    let title: String
    var actionTitle: String?
    var action: (() -> Void)?
    /// The card's colour (the lyrics card is the song's); grey when nil.
    var fill: Color?
    let content: Content

    init(title: String, actionTitle: String? = nil, action: (() -> Void)? = nil, fill: Color? = nil,
         @ViewBuilder content: () -> Content) {
        self.title = title
        self.actionTitle = actionTitle
        self.action = action
        self.fill = fill
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(title).font(.headline.weight(.heavy))
                Spacer()
                if let actionTitle, let action {
                    Button(actionTitle, action: action)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .buttonStyle(.plain)
                }
            }
            content
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(fill ?? Color.surface, in: RoundedRectangle(cornerRadius: 14))
    }
}
