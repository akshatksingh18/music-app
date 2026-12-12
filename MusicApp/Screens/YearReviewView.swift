import MusicCore
import SwiftUI

/// Stats → Your year: the year's minutes, plays, top songs and artists and biggest month, from
/// the months kept on the phone (`YearSummary`). Plays or saves the top songs and shares a card.
struct YearSection: View {
    @Environment(MusicService.self) private var music
    @Environment(LibraryStore.self) private var library
    @State private var picked: Int?
    /// The share card, drawn once per year and play count.
    @State private var card: UIImage?

    var body: some View {
        let months = library.library.listeningMonths()
        let years = YearSummary.years(in: months)
        if let year = picked.flatMap({ years.contains($0) ? $0 : nil }) ?? years.first {
            let summary = YearSummary(year: year, months: months)
            // Spotify history songs not found on YouTube Music cannot play.
            let songs = library.library.playable(summary.songs.map { $0.item }.filter { $0.videoId != nil })
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("Your \(String(year))").font(.title3.bold())
                    Spacer()
                    if years.count > 1 {
                        Menu {
                            Picker("Year", selection: Binding(get: { year }, set: { picked = $0 })) {
                                ForEach(years, id: \.self) { Text(String($0)).tag($0) }
                            }
                        } label: {
                            Label("Year", systemImage: "calendar").labelStyle(.iconOnly).frame(width: 36, height: 36)
                        }
                        .accessibilityLabel("Pick a year")
                    }
                }
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(summary.minutes.formatted()).font(.largeTitle.bold().monospacedDigit())
                    Text("minutes · \(summary.plays.formatted()) plays").foregroundStyle(.secondary)
                }
                if let month = summary.topMonth {
                    Label("Biggest month: \(Self.monthName(month))", systemImage: "chart.bar").font(.subheadline)
                }
                Label("Music in \(summary.monthsListened) month\(summary.monthsListened == 1 ? "" : "s")", systemImage: "calendar")
                    .font(.subheadline)
                if let first = summary.first, first.item.videoId != nil {
                    // Spotify Wrapped's Intro Track.
                    Button { music.play(first.item, from: "Your first song of \(String(year))") } label: {
                        Label("First song: \(first.item.title) · \(first.item.artist), \(first.at.formatted(.dateTime.month(.abbreviated).day()))",
                              systemImage: "play.circle")
                            .font(.subheadline).lineLimit(1)
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("Plays it")
                }
                ranked("Top songs", summary.songs.prefix(5).map { "\($0.item.title) · \($0.item.artist)" })
                ranked("Top artists", summary.artists.prefix(5).map(\.name))
                if let share = summary.topArtistShare, let top = summary.artists.first {
                    Text("\(top.name) is \(share)% of your plays this year.").font(.footnote).foregroundStyle(.secondary)
                }
                HStack(spacing: 10) {
                    Button("Play top songs", systemImage: "play.fill") {
                        music.play(list: songs, startingAt: 0, name: "Top songs \(String(year))")
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(songs.isEmpty)
                    Menu {
                        Button("Save top songs as playlist", systemImage: "text.badge.plus") {
                            library.createPlaylist(named: "Top songs \(String(year))", items: songs)
                            library.notify("Saved \(MusicService.songs(songs.count)) as Top songs \(String(year))")
                        }
                        .disabled(songs.isEmpty)
                        if let image = card {
                            ShareLink(item: Image(uiImage: image), preview: SharePreview("My \(String(year)) in music", image: Image(uiImage: image))) {
                                Label("Share card", systemImage: "square.and.arrow.up")
                            }
                        }
                    } label: {
                        Label("More", systemImage: "ellipsis.circle").labelStyle(.iconOnly).frame(width: 36, height: 36)
                    }
                    .accessibilityLabel("Save or share your year")
                }
                .padding(.top, 4)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .background(Color.surface, in: RoundedRectangle(cornerRadius: 12))
            .padding(.vertical, 14)
            .task(id: "\(year)-\(summary.plays)") { card = YearCard(summary: summary).rendered() }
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

    /// "2026-09" as "September".
    static func monthName(_ month: String) -> String {
        let parts = month.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 2, let date = Calendar.current.date(from: DateComponents(year: parts[0], month: parts[1], day: 1)) else {
            return month
        }
        return date.formatted(.dateTime.month(.wide))
    }
}

/// The shared card: the year, minutes, top five artists and songs and the first song, on black
/// with the accent.
struct YearCard: View {
    let summary: YearSummary

    static let size = CGSize(width: 360, height: 530)

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("My \(String(summary.year)) in music").font(.headline).foregroundStyle(Color.appAccent)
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

    /// The card as an image at three times its size.
    @MainActor
    func rendered() -> UIImage? {
        let renderer = ImageRenderer(content: environment(\.colorScheme, .dark))
        renderer.scale = 3
        return renderer.uiImage
    }
}
