import MusicCore
import SwiftUI

/// A top artist's share card from Your year (Spotify Wrapped's Top Artist Trading Cards): rank,
/// plays, share of the listening, months on top, since when and their top songs.
struct ArtistCard: View {
    let stats: ArtistCardStats
    /// "2026" or "all time".
    let period: String

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("My #\(stats.rank) artist of \(period)").font(.headline).foregroundStyle(Color.appAccent)
            Text(stats.name).font(.system(size: 36, weight: .bold)).lineLimit(2).minimumScaleFactor(0.6)
            VStack(alignment: .leading, spacing: 6) {
                fact("\(stats.plays.formatted()) plays", "play.fill")
                fact("\(stats.share)% of my listening", "chart.pie.fill")
                if stats.monthsOnTop > 0 {
                    fact("Top artist in \(stats.monthsOnTop) month\(stats.monthsOnTop == 1 ? "" : "s")", "crown.fill")
                }
                if let since = stats.since {
                    fact("Listening since \(MonthSummary(month: since).title)", "calendar")
                }
            }
            if !stats.songs.isEmpty {
                VStack(alignment: .leading, spacing: 3) {
                    Text("TOP SONGS").font(.caption.bold()).opacity(0.6)
                    ForEach(Array(stats.songs.enumerated()), id: \.offset) { entry in
                        Text("\(entry.offset + 1)  \(entry.element)").font(.system(size: 17, weight: .semibold)).lineLimit(1)
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(.white)
        .padding(24)
        .frame(width: YearCard.size.width, height: YearCard.size.height, alignment: .topLeading)
        .background(Color.black, in: RoundedRectangle(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(Color.appAccent.opacity(0.6), lineWidth: 2))
    }

    private func fact(_ text: String, _ symbol: String) -> some View {
        Label(text, systemImage: symbol).font(.system(size: 17, weight: .semibold))
    }
}

/// A drawn share card and whose it is.
struct RenderedCard: Identifiable {
    let name: String
    let image: UIImage

    var id: String { name }
}

extension View {
    /// The view as a dark image at three times its size, for a share card.
    @MainActor
    func renderedCard() -> UIImage? {
        let renderer = ImageRenderer(content: environment(\.colorScheme, .dark))
        renderer.scale = 3
        return renderer.uiImage
    }
}
