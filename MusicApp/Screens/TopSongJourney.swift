import Charts
import MusicCore
import SwiftUI

/// Your year's top song, month by month (Spotify Wrapped's Top Song Journey); its best month
/// stands out.
struct TopSongJourney: View {
    let song: MediaItem
    /// `YearSummary.journey(of:year:in:)`.
    let months: [MonthPlays]

    var body: some View {
        if months.count > 1, let peak = months.max(by: { $0.plays < $1.plays }), peak.plays > 0 {
            VStack(alignment: .leading, spacing: 6) {
                Text("\(song.title), month by month").font(.subheadline.bold()).lineLimit(1)
                Chart(months) { month in
                    BarMark(x: .value("Month", MonthSummary(month: month.month).shortName), y: .value("Plays", month.plays))
                        .foregroundStyle(Color.appAccent.opacity(month.month == peak.month ? 1 : 0.45))
                }
                .chartXScale(domain: months.map { MonthSummary(month: $0.month).shortName })
                .chartYAxis { AxisMarks(position: .leading) }
                .frame(height: 110)
                Text("Most in \(MonthSummary(month: peak.month).name): \(peak.plays) plays").font(.footnote).foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .combine)
        }
    }
}
