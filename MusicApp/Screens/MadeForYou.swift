import MusicCore
import SwiftUI

/// Home's Made for you shelf: lists made on the phone from what was played and liked (On
/// repeat, Discover, artist mixes, Rediscover, years ago, Forgotten favourites).
struct MadeForYouShelf: View {
    @Environment(MusicService.self) private var music
    @Environment(LibraryStore.self) private var library

    var body: some View {
        let history = library.library.history
        let now = Date()
        let radios = Mixes.artistRadios(history: history, now: now)
        let onRepeat = Mixes.onRepeat(history: history, now: now)
        let rediscover = Mixes.rediscover(history: history, now: now)
        let timeMix = Mixes.forThisTime(history: history, now: now)
        let forgotten = library.library.playable(Mixes.forgotten(liked: library.library.liked, history: history, now: now))
        // Spotify Wrapped's Time Machine: this month one to five years back.
        let yearsAgo = library.library.yearsAgo(now: now).map { ($0, library.library.playable($0.month.songs.map(\.item).filter { $0.videoId != nil })) }
            .filter { $0.1.count >= 5 }
        let recentlyLiked = library.library.playable(Mixes.recentlyLiked(library.library.liked))
        let discover = library.library.playable(music.discover?.items ?? [])
        // Spotify Wrapped's discoveries: songs first played in the last 30 days.
        let newFinds = library.library.playable(library.library.newSongs(days: 30, now: now).map(\.item))
        if !radios.isEmpty || onRepeat.count >= 3 || rediscover.count >= 3 || timeMix != nil || forgotten.count >= 5
            || !yearsAgo.isEmpty || recentlyLiked.count >= 5 || discover.count >= 5 || newFinds.count >= 5 {
            SectionHeader("Made for you")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 12) {
                    if let timeMix {
                        MixCard(title: timeMix.title, subtitle: "What you play around this time", items: timeMix.items) {
                            music.shuffle(list: timeMix.items, name: timeMix.title)
                        }
                    }
                    if onRepeat.count >= 3 {
                        MixCard(title: "On repeat", subtitle: "\(onRepeat.count) songs you play most", items: onRepeat) {
                            music.play(list: onRepeat, startingAt: 0, name: "On repeat")
                        }
                    }
                    if discover.count >= 5 {
                        MixCard(title: "Discover", subtitle: "\(discover.count) songs new to you, this week", items: discover,
                                note: Mixes.discoverBasis(music.discover?.seeds ?? []),
                                renew: { Task { await music.loadDiscover(fresh: true) } }) {
                            music.play(list: discover, startingAt: 0, name: "Discover")
                        }
                    }
                    if newFinds.count >= 5 {
                        MixCard(title: "New finds", subtitle: "\(MusicService.songs(newFinds.count)) first heard in 30 days", items: newFinds) {
                            music.play(list: newFinds, startingAt: 0, name: "New finds")
                        }
                    }
                    if recentlyLiked.count >= 5 {
                        MixCard(title: "Recently liked", subtitle: "Your \(recentlyLiked.count) newest likes", items: recentlyLiked) {
                            music.play(list: recentlyLiked, startingAt: 0, name: "Recently liked")
                        }
                    }
                    ForEach(radios) { radio in
                        MixCard(title: radio.title, subtitle: radio.subtitle, artwork: radio.artwork(size: 400)) {
                            music.play(radio, from: radio.title)
                        }
                    }
                    if rediscover.count >= 3 {
                        MixCard(title: "Rediscover", subtitle: "Played before, not lately", items: rediscover) {
                            music.shuffle(list: rediscover, name: "Rediscover")
                        }
                    }
                    ForEach(yearsAgo, id: \.0.years) { entry in
                        let (back, songs) = entry
                        MixCard(title: back.title, subtitle: "Your top songs, \(back.month.title)", items: songs) {
                            music.play(list: songs, startingAt: 0, name: back.title)
                        }
                    }
                    if forgotten.count >= 5 {
                        MixCard(title: "Forgotten favourites", subtitle: "Liked, not played lately", items: forgotten) {
                            music.play(list: forgotten, startingAt: 0, name: "Forgotten favourites")
                        }
                    }
                }
            }
        }
    }
}

/// A list made on the phone: artwork with a play badge, title and what it is.
struct MixCard: View {
    let title: String
    let subtitle: String
    /// The mix's songs, when known: a long press offers shuffle, queue and save.
    let items: [MediaItem]
    /// Shown atop the long-press menu (what the mix grew from).
    let note: String?
    /// New picks: makes the mix again from other songs.
    let renew: (() -> Void)?
    let action: () -> Void
    private let artwork: URL?

    /// `artwork` defaults to the first song's.
    init(title: String, subtitle: String, artwork: URL? = nil, items: [MediaItem] = [], note: String? = nil,
         renew: (() -> Void)? = nil, action: @escaping () -> Void) {
        self.title = title
        self.subtitle = subtitle
        self.items = items
        self.note = note
        self.renew = renew
        self.action = action
        self.artwork = artwork ?? items.first?.artwork(size: 400)
    }
    @Environment(MusicService.self) private var music

    /// The cards' colour bands (Spotify's daily mixes), one per mix by its title.
    static let bands: [Color] = [
        Color(red: 0.91, green: 0.64, blue: 0.24), Color(red: 0.3, green: 0.76, blue: 0.66), Color(red: 0.84, green: 0.36, blue: 0.48),
        Color(red: 0.45, green: 0.55, blue: 0.95), Color(red: 0.62, green: 0.8, blue: 0.3), Color(red: 0.75, green: 0.45, blue: 0.9),
    ]

    /// Spotify's mix cards: a large cover with the mix's name on it and a colour band under it.
    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 6) {
                Artwork(url: artwork, size: 156, corner: 6)
                    .overlay {
                        LinearGradient(colors: [.clear, .black.opacity(0.55)], startPoint: .center, endPoint: .bottom)
                            .clipShape(RoundedRectangle(cornerRadius: 6))
                    }
                    .overlay(alignment: .bottomLeading) {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(title)
                                .font(.headline.weight(.heavy))
                                .foregroundStyle(.white)
                                .lineLimit(2)
                                .shadow(color: .black.opacity(0.4), radius: 6)
                                .padding(.horizontal, 10)
                            Self.bands[HomeTiles.band(for: title, palette: Self.bands.count)]
                                .frame(height: 6)
                        }
                        .clipShape(UnevenRoundedRectangle(bottomLeadingRadius: 6, bottomTrailingRadius: 6))
                    }
                    .accessibilityHidden(true)
                Text(subtitle).font(.caption).foregroundStyle(.secondary).lineLimit(2)
            }
            .frame(width: 156, alignment: .leading)
            .contentShape(Rectangle())
            .accessibilityElement(children: .combine)
            .accessibilityLabel("\(title), \(subtitle)")
        }
        .buttonStyle(.plain)
        .contextMenu {
            if let note {
                Text(note)
            }
            if let renew {
                Button("New picks", systemImage: "arrow.clockwise", action: renew)
            }
            if !items.isEmpty {
                Button("Play", systemImage: "play.fill", action: action)
                Button("Shuffle", systemImage: "shuffle") { music.shuffle(list: items, name: title) }
                QueueSongsButtons(songs: items, name: title)
                SaveAsPlaylistButton(name: title, items: items)
            }
        }
    }
}
