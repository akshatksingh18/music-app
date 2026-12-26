import MusicCore
import SwiftUI

/// Search before typing (Spotify's): four categories, then YouTube Music's moods and genres as
/// flat coloured tiles with a tilted cover.
struct BrowseTiles: View {
    let moods: [MoodGroup]
    @Environment(LibraryStore.self) private var library

    private static let columns = [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)]
    static let newReleases = Mood(title: "New releases", browseId: "FEmusic_new_releases", params: nil, color: 0)
    static let charts = Mood(title: "Charts", browseId: "FEmusic_charts", params: nil, color: 0)

    var body: some View {
        LazyVGrid(columns: Self.columns, spacing: 14) {
            category("New releases", .mood(Self.newReleases), mood: Self.newReleases)
            category("Charts", .mood(Self.charts), mood: Self.charts)
            category("Made for you", .madeForYou, color: Color(rgb: 0x8D67AB), cover: library.library.history.first?.item.artwork(size: 200))
            category("Your top songs", .stats, color: Color(rgb: 0x1E3264), cover: library.library.liked.first?.artwork(size: 200))
        }
        .padding(.top, 8)
        ForEach(moods) { group in
            SectionHeader(group.title)
            LazyVGrid(columns: Self.columns, spacing: 16) {
                ForEach(group.moods) { mood in
                    NavigationLink(value: Route.mood(mood)) {
                        BrowseTile(title: mood.title, color: mood.browseColor, height: 104, coverSide: 72, mood: mood)
                    }
                    .buttonStyle(.tap)
                }
            }
        }
    }

    private func category(_ title: String, _ route: Route, mood: Mood? = nil, color: Color = .surfaceRaised, cover: URL? = nil) -> some View {
        NavigationLink(value: route) {
            BrowseTile(title: title, color: mood?.browseColor ?? color, height: 64, coverSide: 56, mood: mood, fixedCover: cover)
        }
        .buttonStyle(.tap)
    }
}

extension Mood {
    /// Its browse tile's colour, which also fades down from its page's top.
    var browseColor: Color {
        switch id {
        case BrowseTiles.newReleases.id: Color(rgb: 0xDC148C)
        case BrowseTiles.charts.id: Color(rgb: 0x006450)
        default: BrowseTile.color(for: title)
        }
    }
}

/// One browse tile: a flat strong colour, its name in bold white and a cover tilted out of the
/// corner. A mood's cover is the first one on its own page.
private struct BrowseTile: View {
    let title: String
    let color: Color
    let height: CGFloat
    let coverSide: CGFloat
    var mood: Mood?
    var fixedCover: URL?
    @Environment(MusicService.self) private var music
    @Environment(PlayerController.self) private var player
    @State private var covers = MoodCovers.shared

    var body: some View {
        let cover = fixedCover ?? mood.flatMap { covers.covers[$0.id] }
        Text(title)
            .font(.body.bold())
            .foregroundStyle(.white)
            .lineLimit(2)
            .minimumScaleFactor(0.8)
            .multilineTextAlignment(.leading)
            .padding(12)
            .padding(.trailing, cover == nil ? 0 : coverSide * 0.6)
            .frame(maxWidth: .infinity, minHeight: height, alignment: .topLeading)
            .background(color)
            .overlay(alignment: .bottomTrailing) {
                if let cover {
                    Artwork(url: cover, size: coverSide, corner: 4)
                        .shadow(color: .black.opacity(0.35), radius: 5, y: 2)
                        .rotationEffect(.degrees(22))
                        .offset(x: coverSide * 0.2, y: coverSide * 0.06)
                        .transition(.opacity)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 6))
            .contentShape(Rectangle())
            .task(id: player.canStream) {
                guard let mood, player.canStream else { return }
                await covers.load(mood, music)
            }
    }

    /// Spotify-like flat colours, all dark enough for white text; a name keeps its colour.
    private static let palette: [UInt32] = [
        0x477D95, 0xAF2896, 0xBA5D07, 0xE8115B, 0x608108, 0x503750, 0x8C1932, 0x1E3264, 0x0D73EC, 0x777777, 0x148A08, 0xA56752,
    ]
    private static let named: [String: UInt32] = [
        "Chill": 0x477D95, "Party": 0xAF2896, "Commute": 0xBA5D07, "Energize": 0xE8115B, "Feel good": 0x608108, "Focus": 0x503750,
        "Romance": 0x8C1932, "Sleep": 0x1E3264, "Workout": 0x777777, "Jazz": 0x0D73EC,
    ]

    static func color(for title: String) -> Color {
        Color(rgb: named[title] ?? palette[HomeTiles.band(for: title, palette: palette.count)])
    }
}

extension Color {
    init(rgb: UInt32) {
        self.init(red: Double(rgb >> 16 & 0xFF) / 255, green: Double(rgb >> 8 & 0xFF) / 255, blue: Double(rgb & 0xFF) / 255)
    }
}

/// The covers on the browse tiles, one from each mood's own YouTube Music page. Asked for one at
/// a time as tiles come into view and kept for a week, since YouTube Music's list has none.
@MainActor
@Observable
final class MoodCovers {
    static let shared = MoodCovers()
    private(set) var covers: [String: URL] = [:]
    @ObservationIgnored private var asked: Set<String> = []
    @ObservationIgnored private var last: Task<Void, Never>?

    private static let coversKey = "moodCovers"
    private static let dateKey = "moodCoversAt"

    private init() {
        let kept = UserDefaults.standard
        guard let at = kept.object(forKey: Self.dateKey) as? Date, Date().timeIntervalSince(at) < 7 * 86_400,
              let saved = kept.dictionary(forKey: Self.coversKey) as? [String: String] else { return }
        covers = saved.compactMapValues { URL(string: $0) }
    }

    func load(_ mood: Mood, _ music: MusicService) async {
        guard covers[mood.id] == nil, asked.insert(mood.id).inserted else { return }
        let before = last
        let work = Task { @MainActor in
            await before?.value
            guard let shelves = try? await music.shelves(for: mood) else {
                asked.remove(mood.id)
                return
            }
            // Moods share lists, so a cover already on another tile is passed over.
            let used = Set(covers.values)
            let found = shelves.flatMap(\.items).prefix(12).compactMap { $0.artwork(size: 200) }
            guard let cover = found.first(where: { !used.contains($0) }) ?? found.first else { return }
            withAnimation(.easeOut(duration: 0.25)) { covers[mood.id] = cover }
            let kept = UserDefaults.standard
            if covers.count == 1 || kept.object(forKey: Self.dateKey) == nil { kept.set(Date(), forKey: Self.dateKey) }
            kept.set(covers.mapValues(\.absoluteString), forKey: Self.coversKey)
        }
        last = work
        await work.value
    }
}

/// Search's Made for you: the phone's mixes, two to a row.
struct MadeForYouPage: View {
    var body: some View {
        ScrollView {
            MadeForYouShelf(asPage: true)
                .padding(.horizontal, 16)
                .padding(.bottom, 24)
        }
        .navigationTitle("Made for you")
    }
}
