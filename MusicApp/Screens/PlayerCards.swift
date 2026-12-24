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
    @Environment(LibraryStore.self) private var library
    @State private var artist: ArtistPage?
    @State private var artistLoaded: String?

    var body: some View {
        VStack(spacing: 14) {
            if !lyricsShown, item?.videoId != nil {
                PlayerCard(title: "Lyrics", fill: colors.card) {
                    LyricsPanel(item: item, preview: true).frame(height: 320)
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
                        .buttonStyle(.tap)
                        .accessibilityHint("Opens the queue")
                    }
                }
            }
        }
    }

    /// The artist's picture, audience and bio from their YouTube Music page (a tap opens it), and
    /// ways on from there.
    @ViewBuilder
    private var artistCard: some View {
        if let item, let artistId = item.artistId {
            let page = MediaItem(kind: .artist, title: artist?.name ?? item.artist, artist: item.artist,
                                 thumbnail: artist?.thumbnail, browseId: artistId)
            VStack(spacing: 14) {
                ArtistAboutCard(name: page.title, detail: artist?.detail ?? "", about: artist?.about ?? "",
                                thumbnail: artist?.thumbnail, heading: "About the artist") {
                    let following = library.isFollowing(artistId)
                    Button(following ? "Following" : "Follow") { library.toggleFollow(page) }
                        .buttonStyle(.bordered).buttonBorderShape(.capsule)
                        .tint(following ? Color.appAccent : Color.primary)
                }
                .onTapGesture { screens.open(.artist(page)) }
                .accessibilityAction(named: "Open artist") { screens.open(.artist(page)) }
                if let artist { ExploreArtist(artist: artist) }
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

/// Explore the artist (Spotify's): tall picture tiles for their songs, their mix and artists like
/// them, as far as their page has them.
private struct ExploreArtist: View {
    let artist: ArtistPage
    @Environment(MusicService.self) private var music
    @Environment(AppScreens.self) private var screens

    var body: some View {
        let songs = artist.shelves.first { $0.title == "Top songs" }?.items ?? []
        let alike = artist.shelves.first { $0.items.first?.kind == .artist }
        if artist.songsBrowseId != nil || artist.radio != nil || alike != nil {
            PlayerCard(title: "Explore \(artist.name)") {
                HStack(spacing: 10) {
                    if let id = artist.songsBrowseId {
                        tile("Songs by \(artist.name)", songs.first) {
                            screens.open(.collection(MediaItem(kind: .playlist, title: "\(artist.name): songs", browseId: id)))
                        }
                    }
                    if let radio = artist.radio {
                        tile("\(artist.name) mix", songs.dropFirst().first) { music.play(radio, from: "\(artist.name) mix") }
                    }
                    if let alike {
                        tile("Similar artists", alike.items.first) { screens.openAll(alike) }
                    }
                }
            }
        }
    }

    private func tile(_ title: String, _ picture: MediaItem?, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            ArtworkFill(url: picture?.artwork(size: 400), pixels: 400)
                .frame(maxWidth: .infinity)
                .frame(height: 170)
                .background(Color.surfaceRaised)
                .overlay { LinearGradient(colors: [.clear, .black.opacity(0.8)], startPoint: .center, endPoint: .bottom) }
                .overlay(alignment: .bottomLeading) {
                    Text(title).font(.footnote.bold()).lineLimit(3).multilineTextAlignment(.leading).padding(10)
                }
                .clipShape(RoundedRectangle(cornerRadius: 8))
        }
        .buttonStyle(.tap)
        .accessibilityLabel(title)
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
                Text(title).font(.headline.bold())
                Spacer()
                if let actionTitle, let action {
                    Button(actionTitle, action: action)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .buttonStyle(.tap)
                }
            }
            content
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(fill ?? Color.surface, in: RoundedRectangle(cornerRadius: 12))
    }
}
