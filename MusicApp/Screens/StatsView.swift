import Charts
import MusicCore
import SwiftUI

/// Listening stats from the history kept on the phone: minutes, plays, streak, a bar per day,
/// top songs and top artists, for the last week, month or 90 days.
struct StatsView: View {
    enum Period: Int, CaseIterable, Identifiable {
        case week = 7, month = 30, quarter = 90
        var id: Int { rawValue }
        var title: String {
            switch self {
            case .week: "7 days"
            case .month: "30 days"
            case .quarter: "90 days"
            }
        }
    }

    @Environment(MusicService.self) private var music
    @Environment(LibraryStore.self) private var library
    @Environment(AppScreens.self) private var screens
    @State private var period: Period = .week

    var body: some View {
        let stats = ListeningStats(history: library.library.history, days: period.rawValue, now: Date())
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Picker("Period", selection: $period) {
                    ForEach(Period.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .padding(.vertical, 12)

                recapCard
                if stats.plays == 0 {
                    Text("Nothing played in the last \(period.title). Stats come from what you play in this app.")
                        .foregroundStyle(.secondary).padding(.vertical, 30)
                } else {
                    numbers(stats)
                    chart(stats)
                    topSongs(stats)
                    topArtists(stats)
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .navigationTitle("Your stats")
    }

    /// This week against last week, top song and artist, artists new this week.
    @ViewBuilder
    private var recapCard: some View {
        let recap = WeeklyRecap(history: library.library.history, now: Date())
        if recap.plays > 0 {
            VStack(alignment: .leading, spacing: 8) {
                Text("Your week").font(.headline)
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text("\(recap.minutes)").font(.largeTitle.bold().monospacedDigit())
                    Text("minutes").foregroundStyle(.secondary)
                    if let change = recap.change {
                        Text(change >= 0 ? "▲ \(change)%" : "▼ \(-change)%")
                            .font(.footnote.bold())
                            .foregroundStyle(change >= 0 ? Color.appAccent : .secondary)
                        Text("vs last week").font(.footnote).foregroundStyle(.secondary)
                    }
                }
                if let song = recap.topSong {
                    Label("Top song: \(song.item.title) (\(song.plays)×)", systemImage: "music.note").font(.subheadline)
                }
                if let artist = recap.topArtist {
                    Label("Top artist: \(artist.name)", systemImage: "person").font(.subheadline)
                }
                if !recap.newArtists.isEmpty {
                    Label("New to you: " + recap.newArtists.prefix(3).joined(separator: ", ")
                        + (recap.newArtists.count > 3 ? " and \(recap.newArtists.count - 3) more" : ""), systemImage: "sparkles")
                        .font(.subheadline)
                }
                if recap.streak > 1 {
                    Label("\(recap.streak)-day listening streak", systemImage: "flame").font(.subheadline)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .background(Color.surface, in: RoundedRectangle(cornerRadius: 12))
            .padding(.bottom, 14)
        }
    }

    private func numbers(_ stats: ListeningStats) -> some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
            Tile(value: "\(stats.minutes)", label: "minutes")
            Tile(value: "\(stats.plays)", label: "plays")
            Tile(value: "\(stats.streak)", label: stats.streak == 1 ? "day streak" : "days streak")
            Tile(value: "\(stats.artistCount)", label: stats.artistCount == 1 ? "artist" : "artists")
        }
    }

    private func chart(_ stats: ListeningStats) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionHeader("Minutes per day")
            Chart(stats.days) { day in
                BarMark(x: .value("Day", day.day, unit: .day), y: .value("Minutes", day.minutes))
                    .foregroundStyle(Color.appAccent)
            }
            .chartYAxis { AxisMarks(position: .leading) }
            .frame(height: 160)
            if let hour = stats.busiestHour {
                SectionHeader("Your listening clock")
                Chart(Array(stats.hours.enumerated()), id: \.offset) { entry in
                    BarMark(x: .value("Hour", entry.offset), y: .value("Plays", entry.element))
                        .foregroundStyle(Color.appAccent.opacity(entry.offset == hour ? 1 : 0.45))
                }
                .chartXScale(domain: 0...23)
                .chartXAxis {
                    AxisMarks(values: [0, 6, 12, 18, 23]) { value in
                        AxisGridLine()
                        AxisValueLabel { Text(value.as(Int.self).map(clockLabel) ?? "") }
                    }
                }
                .chartYAxis(.hidden)
                .frame(height: 110)
                Text("You listen most around \(hourText(hour)).").font(.footnote).foregroundStyle(.secondary)
            }
        }
    }

    private func clockLabel(_ hour: Int) -> String {
        switch hour {
        case 0: "12a"
        case 12: "12p"
        case 23: "11p"
        default: hour < 12 ? "\(hour)a" : "\(hour - 12)p"
        }
    }

    @ViewBuilder
    private func topSongs(_ stats: ListeningStats) -> some View {
        let songs = Array(stats.topSongs.prefix(10))
        // Play and Save take the top 50 of the period; the list shows ten.
        let top = library.library.playable(stats.topSongs.prefix(50).map(\.item))
        let name = "Top songs, \(period.title)"
        SectionHeader(title: "Top songs") {
            Menu("Play") {
                Button("Play top \(top.count)", systemImage: "play.fill") { music.play(list: top, startingAt: 0, name: name) }
                Button("Shuffle top \(top.count)", systemImage: "shuffle") { music.shuffle(list: top, name: name) }
                Button("Save as playlist", systemImage: "text.badge.plus") {
                    let title = "Top songs, " + Date().formatted(.dateTime.month(.abbreviated).year())
                    library.createPlaylist(named: title, items: top)
                    library.notify("Saved \(MusicService.songs(top.count)) as \(title)")
                }
            }
            .disabled(top.isEmpty)
        }
        ForEach(Array(songs.enumerated()), id: \.element.id) { index, song in
            HStack(spacing: 10) {
                Text("\(index + 1)").font(.callout.monospacedDigit()).foregroundStyle(.secondary).frame(width: 22)
                ItemRow(item: song.item) { music.play(list: songs.map(\.item), startingAt: index, name: "Top songs, \(period.title)") }
                Text("\(song.plays)×").font(.footnote.monospacedDigit()).foregroundStyle(.secondary)
            }
        }
    }

    @ViewBuilder
    private func topArtists(_ stats: ListeningStats) -> some View {
        SectionHeader("Top artists")
        ForEach(Array(stats.topArtists.prefix(5).enumerated()), id: \.element.id) { index, artist in
            Button {
                if let id = artist.sample.artistId {
                    screens.open(.artist(MediaItem(kind: .artist, title: artist.name, browseId: id)))
                } else {
                    screens.open(.artistSongs(artist.name))
                }
            } label: {
                HStack(spacing: 12) {
                    Text("\(index + 1)").font(.callout.monospacedDigit()).foregroundStyle(.secondary).frame(width: 22)
                    Artwork(url: artist.sample.thumbnail, size: 44, circle: true)
                    Text(artist.name).lineLimit(1)
                    Spacer()
                    Text("\(artist.plays) plays").font(.footnote).foregroundStyle(.secondary)
                }
                .padding(.vertical, 4)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }

    private func hourText(_ hour: Int) -> String {
        var parts = DateComponents()
        parts.hour = hour
        guard let date = Calendar.current.date(from: parts) else { return "\(hour):00" }
        return date.formatted(date: .omitted, time: .shortened)
    }
}

private struct Tile: View {
    let value: String
    let label: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(.title.bold().monospacedDigit())
            Text(label).font(.footnote).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(Color.surface, in: RoundedRectangle(cornerRadius: 10))
    }
}
