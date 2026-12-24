import MusicCore
import SwiftUI

/// Under the full player, scrolled to (Spotify's): the lyrics, the artist and music like the song.
struct PlayerCards: View {
    let item: MediaItem?
    @Environment(MusicService.self) private var music
    @Environment(AppScreens.self) private var screens
    @State private var artist: ArtistPage?
    @State private var artistLoaded: String?

    var body: some View {
        // Each its own row of the player's lazy stack, so it loads as it comes near.
        Group {
            if item?.videoId != nil { LyricsPreviewCard(item: item) }
            artistCard
            if item?.videoId != nil { RelatedCard(item: item).padding(.bottom, 18) }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 14)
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
                    FollowChip(artist: page)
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

/// Songs, playlists and artists like the song playing; Show all has every shelf.
private struct RelatedCard: View {
    let item: MediaItem?
    @Environment(MusicService.self) private var music
    @Environment(AppScreens.self) private var screens
    @State private var shelf: Shelf?

    var body: some View {
        PlayerCard(title: "Related music", actionTitle: "Show all", action: { screens.showRelated = true }) {
            if let shelf {
                SideShelf {
                    ForEach(shelf.items.prefix(10)) { song in
                        ItemCard(item: song, size: 128) {
                            if song.isTrack { music.play(song, from: shelf.title) } else { screens.openOrPlay(song, music) }
                        }
                    }
                }
            } else {
                Text("More like this song, from YouTube Music.").font(.footnote).foregroundStyle(.secondary)
            }
        }
        .task(id: item?.videoId) {
            shelf = nil
            guard let id = item?.videoId, music.player.canStream else { return }
            let found = try? await music.related(for: id)
            guard !Task.isCancelled else { return }
            shelf = found?.first { !$0.items.isEmpty }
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
