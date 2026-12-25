import MusicCore
import SwiftUI

/// Stats → Your year: the year's minutes, plays, top songs and artists and biggest month, from
/// the months kept on the phone (`YearSummary`), or All time from the year menu (Apple Music
/// Replay's all-time view). Plays or saves the top songs and shares a card.
struct YearSection: View {
    @Environment(MusicService.self) private var music
    @Environment(LibraryStore.self) private var library
    @State private var picked: Int?
    @State private var allTime = false
    /// The share card, drawn once per year and play count.
    @State private var card: UIImage?
    /// The top artists' cards, drawn with it.
    @State private var artistCards: [RenderedCard] = []
    /// `LocalLibrary.listeningMonths()`, from Stats.
    let months: [MonthSummary]

    var body: some View {
        let years = YearSummary.years(in: months)
        if let newest = years.first {
            let year = allTime ? nil : picked.flatMap { years.contains($0) ? $0 : nil } ?? newest
            let summary = YearSummary(year: year, months: months)
            let name = year.map { String($0) } ?? "all time"
            // Spotify history songs not found on YouTube Music cannot play.
            let songs = library.library.playable(summary.songs.map { $0.item }.filter { $0.videoId != nil })
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text(year.map { "Your \(String($0))" } ?? "All time").font(.title3.bold())
                    Spacer()
                    if years.count > 1 {
                        OptionsButton("Pick a year") {
                            // 0 stands for All time.
                            ChoiceRows(all: [0] + years, picked: Binding(get: { year ?? 0 }, set: { allTime = $0 == 0; if $0 != 0 { picked = $0 } })) {
                                $0 == 0 ? "All time" : String($0)
                            }
                        } label: {
                            Label("Year", systemImage: "calendar").labelStyle(.iconOnly).frame(width: 36, height: 36)
                        }
                        .accessibilityLabel("Pick a year or all time")
                    }
                }
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(summary.minutes.formatted()).font(.largeTitle.bold().monospacedDigit())
                    Text("minutes · \(summary.plays.formatted()) plays").foregroundStyle(.secondary)
                }
                if let month = summary.topMonth {
                    Label("Biggest month: \(MonthSummary(month: month).name)", systemImage: "chart.bar").font(.subheadline)
                }
                if let line = busiestDayLine(summary) {
                    Label(line, systemImage: "calendar.badge.clock").font(.subheadline)
                }
                Label(monthsLine(summary), systemImage: "calendar").font(.subheadline)
                if let first = summary.first, first.item.videoId != nil {
                    // Spotify Wrapped's Intro Track.
                    Button { music.play(first.item, from: year.map { "Your first song of \(String($0))" } ?? "Your first song here") } label: {
                        Label("First song: \(first.item.title) · \(first.item.artist), \(first.at.formatted(.dateTime.month(.abbreviated).day()))",
                              systemImage: "play.circle")
                            .font(.subheadline).lineLimit(1)
                    }
                    .buttonStyle(.tap)
                    .accessibilityHint("Plays it")
                }
                ranked("Top songs", summary.songs.prefix(5).map { "\($0.item.title) · \($0.item.artist)" })
                if let year, let top = summary.songs.first {
                    TopSongJourney(song: top.item, months: YearSummary.journey(of: top.item, year: year, in: months))
                }
                ranked("Top artists", summary.artists.prefix(5).map(\.name))
                if let share = summary.topArtistShare, let top = summary.artists.first {
                    Text("\(top.name) is \(share)% of your plays \(year == nil ? "of all time" : "this year").").font(.footnote).foregroundStyle(.secondary)
                }
                if year == nil, years.count > 1 {
                    yearByYear(YearSummary.timeline(in: months))
                }
                HStack(spacing: 10) {
                    Button("Play top songs", systemImage: "play.fill") {
                        music.play(list: songs, startingAt: 0, name: "Top songs, \(name)")
                    }
                    .mainButton()
                    .disabled(songs.isEmpty)
                    OptionsButton(year.map { "Your \(String($0))" } ?? "All time") {
                        Button("Save top songs as playlist", systemImage: "text.badge.plus") {
                            library.createPlaylist(named: "Top songs, \(name)", items: songs)
                            library.notify("Saved \(MusicService.songs(songs.count)) as Top songs, \(name)")
                        }
                        .disabled(songs.isEmpty)
                        if let image = card {
                            ShareLink(item: Image(uiImage: image), preview: SharePreview(YearCard.title(of: summary), image: Image(uiImage: image))) {
                                Label("Share card", systemImage: "square.and.arrow.up")
                            }
                            .optionShare()
                        }
                        if !artistCards.isEmpty {
                            OptionMenu("Share an artist card", systemImage: "person.crop.square") {
                                ForEach(artistCards) { card in
                                    ShareLink(item: Image(uiImage: card.image), preview: SharePreview(card.name, image: Image(uiImage: card.image))) {
                                        Text(card.name)
                                    }
                                    .optionShare()
                                }
                            }
                        }
                        ReceiptShareLink(period: name, lines: ListeningReceipt.lines(summary.songs), plays: summary.plays, minutes: summary.minutes).optionShare()
                    } label: {
                        Label("More", systemImage: "ellipsis.circle").labelStyle(.iconOnly).frame(width: 36, height: 36)
                    }
                    .accessibilityLabel(year == nil ? "Save or share all time" : "Save or share your year")
                }
                .padding(.top, 4)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .background(Color.surface, in: RoundedRectangle(cornerRadius: 12))
            .padding(.vertical, 14)
            .task(id: "\(name)-\(summary.plays)") {
                card = YearCard(summary: summary).renderedCard()
                artistCards = summary.artistCards(in: months).compactMap { stats in
                    ArtistCard(stats: stats, period: name).renderedCard().map { RenderedCard(name: stats.name, image: $0) }
                }
            }
        }
    }

    /// "Busiest day: Sep 14 · 212 min" (My Deezer Year's calendar); "recorded" while some
    /// months were kept before their days were.
    private func busiestDayLine(_ summary: YearSummary) -> String? {
        guard let day = summary.busiestDay, let date = day.date() else { return nil }
        let style: Date.FormatStyle = summary.isAllTime ? .dateTime.month(.abbreviated).day().year() : .dateTime.month(.abbreviated).day()
        return "\(summary.everyDayKnown ? "Busiest day" : "Busiest recorded day"): \(date.formatted(style)) · \(day.minutes.formatted()) min"
    }

    /// "Music in 9 months", or for all time "Music in 26 months over 3 years, since March 2024".
    private func monthsLine(_ summary: YearSummary) -> String {
        let months = "Music in \(summary.monthsListened) month\(summary.monthsListened == 1 ? "" : "s")"
        guard summary.isAllTime, let since = summary.since else { return months }
        let years = summary.yearsListened > 1 ? " over \(summary.yearsListened) years" : ""
        return months + years + ", since " + MonthSummary(month: since).title
    }

    /// All time's Year by year (Spotify Wrapped's Time Machine): each year's minutes, change on
    /// the year before and top artist and song; tapping one opens that year.
    private func yearByYear(_ timeline: [YearSummary]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Year by year").font(.subheadline.bold()).padding(.top, 4)
            ForEach(Array(timeline.enumerated()), id: \.offset) { item in
                let entry = item.element
                let earlier = timeline.indices.contains(item.offset + 1) ? timeline[item.offset + 1] : nil
                if let number = entry.year {
                    Button {
                        picked = number
                        allTime = false
                    } label: {
                        VStack(alignment: .leading, spacing: 1) {
                            HStack(spacing: 6) {
                                Text(String(number)).font(.subheadline.bold())
                                Text("\(entry.minutes.formatted()) min").font(.subheadline.monospacedDigit())
                                if let change = entry.change(from: earlier) {
                                    Text(change.changeLabel).font(.caption.bold())
                                        .foregroundStyle(change >= 0 ? Color.appAccent : .secondary)
                                }
                            }
                            let tops = [entry.artists.first?.name, entry.songs.first?.item.title].compactMap { $0 }
                            if !tops.isEmpty {
                                Text(tops.joined(separator: " · ")).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.tap)
                    .accessibilityHint("Opens your \(String(number))")
                }
            }
        }
    }

    private func ranked(_ title: String, _ names: [String]) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.subheadline.bold()).padding(.top, 4)
            ForEach(Array(names.enumerated()), id: \.offset) { entry in
                Text("\(entry.offset + 1). \(entry.element)").font(.subheadline).lineLimit(1)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// The shared card: the year, minutes, top five artists and songs and the first song, on black
/// with the accent.
struct YearCard: View {
    let summary: YearSummary

    static let size = CGSize(width: 360, height: 530)

    static func title(of summary: YearSummary) -> String {
        summary.year.map { "My \(String($0)) in music" } ?? "My music, all time"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(Self.title(of: summary)).font(.headline).foregroundStyle(Color.appAccent)
            VStack(alignment: .leading, spacing: 0) {
                Text(summary.minutes.formatted()).font(.system(size: 44, weight: .bold).monospacedDigit())
                Text("minutes listened").font(.subheadline).opacity(0.75)
            }
            column("Top artists", summary.artists.prefix(5).map(\.name))
            column("Top songs", summary.songs.prefix(5).map(\.item.title))
            if let first = summary.first {
                VStack(alignment: .leading, spacing: 3) {
                    Text("FIRST SONG").font(.caption.bold()).opacity(0.6)
                    Text(first.item.title).font(.system(size: 17, weight: .semibold)).lineLimit(1)
                }
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(.white)
        .padding(24)
        .frame(width: Self.size.width, height: Self.size.height, alignment: .topLeading)
        .background(Color.black, in: RoundedRectangle(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(Color.appAccent.opacity(0.6), lineWidth: 2))
    }

    private func column(_ title: String, _ names: [String]) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title.uppercased()).font(.caption.bold()).opacity(0.6)
            ForEach(Array(names.enumerated()), id: \.offset) { entry in
                Text("\(entry.offset + 1)  \(entry.element)").font(.system(size: 17, weight: .semibold)).lineLimit(1)
            }
        }
    }
}
