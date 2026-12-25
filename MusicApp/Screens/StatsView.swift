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
    @State private var showAllSongs = false
    @State private var showAllArtists = false
    @State private var showAllNew = false
    @State private var showAllNewSongs = false
    @State private var quiz: QuizRound?

    var body: some View {
        let stats = ListeningStats(history: library.library.history, days: period.rawValue, now: Date())
        // Worked out once for the year, milestone and month sections below.
        let months = library.library.listeningMonths()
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
                    ListeningCalendarView()
                    topSongs(stats)
                    topArtists(stats)
                    newArtists
                    newSongs
                    topAlbums(stats)
                    topSources(stats)
                    SkipsSection(days: period.rawValue, period: period.title)
                }
                YearSection(months: months)
                MilestonesSection(months: months)
                MonthsSection(months: months)
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
        }
        .navigationTitle("Your stats")
        .sheet(item: $quiz) { round in
            ListeningQuizView(round: round) { ListeningQuiz.questions(stats: stats, period: round.period) }
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Quiz", systemImage: "questionmark.bubble") { startQuiz(stats) }
                    .disabled(stats.plays == 0)
            }
            ToolbarItem(placement: .topBarTrailing) {
                ReceiptShareLink(period: "Last \(period.title)", lines: ListeningReceipt.lines(stats.topSongs), plays: stats.plays, minutes: stats.minutes)
            }
        }
    }

    /// Spotify's Music Quiz from your own plays over the period shown; too little listening says so.
    private func startQuiz(_ stats: ListeningStats) {
        let questions = ListeningQuiz.questions(stats: stats, period: period.title)
        guard questions.count >= ListeningQuiz.minimumQuestions else {
            library.notify("Play more songs for a quiz on the last \(period.title)")
            return
        }
        quiz = QuizRound(questions: questions, period: period.title)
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
                        Text(change.changeLabel)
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
                if recap.newSongs > 0 {
                    Label("\(MusicService.songs(recap.newSongs)) new to you", systemImage: "sparkle").font(.subheadline)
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
            StatTile(value: "\(stats.minutes)", label: "minutes")
            StatTile(value: "\(stats.plays)", label: "plays")
            StatTile(value: "\(stats.streak)", label: stats.streak == 1 ? "day streak" : "days streak")
            StatTile(value: "\(stats.artistCount)", label: stats.artistCount == 1 ? "artist" : "artists")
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
                Text("You listen most around \(hourText(hour))" + (stats.busiestWeekday.map { ", most on \(Calendar.current.weekdaySymbols[$0 - 1])s" } ?? "") + ".")
                    .font(.footnote).foregroundStyle(.secondary)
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
        let songs = Array(stats.topSongs.prefix(showAllSongs ? 50 : 10))
        // Play and Save take the top 50 of the period; the list shows ten until Show all.
        let top = library.library.playable(stats.topSongs.prefix(50).map(\.item))
        let name = "Top songs, \(period.title)"
        SectionHeader(title: "Top songs") {
            OptionsButton(name) {
                Button("Play top \(top.count)", systemImage: "play.fill") { music.play(list: top, startingAt: 0, name: name) }
                Button("Shuffle top \(top.count)", systemImage: "shuffle") { music.shuffle(list: top, name: name) }
                SaveAsPlaylistButton(name: "Top songs, " + Date().formatted(.dateTime.month(.abbreviated).year()), items: top)
            } label: { Text("Play") }
            .disabled(top.isEmpty)
        }
        ForEach(Array(songs.enumerated()), id: \.element.id) { index, song in
            HStack(spacing: 10) {
                Text("\(index + 1)").font(.callout.monospacedDigit()).foregroundStyle(.secondary).frame(width: 22)
                ItemRow(item: song.item) { music.play(list: songs.map(\.item), startingAt: index, name: "Top songs, \(period.title)") }
                Text("\(song.plays)×").font(.footnote.monospacedDigit()).foregroundStyle(.secondary)
            }
        }
        if stats.topSongs.count > 10, !showAllSongs {
            ShowAllButton(count: stats.topSongs.count) { showAllSongs = true }
        }
    }

    @ViewBuilder
    private func topArtists(_ stats: ListeningStats) -> some View {
        SectionHeader("Top artists")
        if let share = stats.topArtistShare, let top = stats.topArtists.first {
            // Spotify Wrapped's Sound Status, as a plain number.
            Text("\(top.name) is \(share)% of your plays.").font(.footnote).foregroundStyle(.secondary).padding(.bottom, 6)
        }
        ForEach(Array(stats.topArtists.prefix(showAllArtists ? 25 : 5).enumerated()), id: \.element.id) { index, artist in
            artistRow(artist, place: index + 1)
        }
        if stats.topArtists.count > 5, !showAllArtists {
            ShowAllButton(count: stats.topArtists.count) { showAllArtists = true }
        }
    }

    /// Artists first heard in the period (none before it in history or any month kept).
    @ViewBuilder
    private var newArtists: some View {
        let new = library.library.newArtists(days: period.rawValue, now: Date())
        if !new.isEmpty {
            SectionHeader("New to you")
            ForEach(Array(new.prefix(showAllNew ? 25 : 5).enumerated()), id: \.element.id) { index, artist in
                artistRow(artist, place: index + 1)
            }
            if new.count > 5, !showAllNew {
                ShowAllButton(count: new.count) { showAllNew = true }
            }
        }
    }

    /// Songs first heard in the period (none before it in history or any month's top songs).
    @ViewBuilder
    private var newSongs: some View {
        let new = library.library.newSongs(days: period.rawValue, now: Date())
        if !new.isEmpty {
            let items = library.library.playable(new.map(\.item))
            let name = "New songs, \(period.title)"
            SectionHeader(title: "New songs") {
                OptionsButton(name) {
                    Button("Play all \(items.count)", systemImage: "play.fill") { music.play(list: items, startingAt: 0, name: name) }
                    Button("Shuffle them", systemImage: "shuffle") { music.shuffle(list: items, name: name) }
                    SaveAsPlaylistButton(name: "New songs, " + Date().formatted(.dateTime.month(.abbreviated).year()), items: items)
                } label: { Text("Play") }
                .disabled(items.isEmpty)
            }
            let shown = Array(new.prefix(showAllNewSongs ? 50 : 5))
            ForEach(Array(shown.enumerated()), id: \.element.id) { index, song in
                HStack(spacing: 10) {
                    Text("\(index + 1)").font(.callout.monospacedDigit()).foregroundStyle(.secondary).frame(width: 22)
                    ItemRow(item: song.item) { music.play(list: shown.map(\.item), startingAt: index, name: name) }
                    Text("\(song.plays)×").font(.footnote.monospacedDigit()).foregroundStyle(.secondary)
                }
            }
            if new.count > 5, !showAllNewSongs {
                ShowAllButton(count: new.count) { showAllNewSongs = true }
            }
        }
    }

    private func artistRow(_ artist: ArtistPlays, place: Int) -> some View {
        Button {
            if let id = artist.sample.artistId {
                screens.open(.artist(MediaItem(kind: .artist, title: artist.name, browseId: id)))
            } else {
                screens.open(.artistSongs(artist.name))
            }
        } label: {
            HStack(spacing: 12) {
                Text("\(place)").font(.callout.monospacedDigit()).foregroundStyle(.secondary).frame(width: 22)
                Artwork(url: artist.sample.thumbnail, size: 44, circle: true)
                Text(artist.name).lineLimit(1)
                Spacer()
                Text(artist.plays == 1 ? "1 play" : "\(artist.plays) plays").font(.footnote).foregroundStyle(.secondary)
            }
            .padding(.vertical, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.tap)
        .holdOptions(OptionHead(artist.name, cover: artist.sample.thumbnail, circle: true)) { ArtistTopSongsButtons(name: artist.name, id: artist.sample.artistId) }
    }

    /// The albums played most: cards that open the album, or play its songs played here.
    @ViewBuilder
    private func topAlbums(_ stats: ListeningStats) -> some View {
        if !stats.topAlbums.isEmpty {
            SectionHeader("Top albums")
            SideShelf {
                ForEach(stats.topAlbums) { album in
                    Button { open(album) } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Artwork(url: album.sample.thumbnail, size: 120, corner: 6)
                            Text(album.title).font(.caption.bold()).lineLimit(1)
                            Text("\(album.artist) · \(album.plays) plays").font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                        }
                        .frame(width: 120)
                    }
                    .buttonStyle(.tap)
                }
            }
        }
    }

    /// The lists played from most (Wrapped's Top Playlists); a phone playlist's row plays it.
    @ViewBuilder
    private func topSources(_ stats: ListeningStats) -> some View {
        if !stats.topSources.isEmpty {
            SectionHeader("Played from most")
            ForEach(stats.topSources) { source in
                let playlist = library.library.playlists.first { $0.name == source.name }
                Button {
                    if let playlist { music.play(list: library.library.playable(playlist.items), startingAt: 0, name: playlist.name) }
                } label: {
                    HStack {
                        Label(source.name, systemImage: playlist == nil ? "music.note.list" : "play.circle").lineLimit(1)
                        Spacer()
                        Text("\(source.plays) plays").foregroundStyle(.secondary).monospacedDigit()
                    }
                    .font(.subheadline)
                    .padding(.vertical, 4)
                }
                .buttonStyle(.tap)
                .disabled(playlist == nil)
            }
        }
    }

    private func open(_ album: AlbumPlays) {
        if let id = album.sample.albumId {
            screens.open(.collection(MediaItem(kind: .album, title: album.title, artist: album.artist, browseId: id)))
        } else {
            var seen = Set<String>()
            let songs = library.library.playable(library.library.history.map(\.item).filter {
                $0.album == album.title && ($0.videoId.map { seen.insert($0).inserted } ?? false)
            })
            music.play(list: songs, startingAt: 0, name: album.title)
        }
    }

    private func hourText(_ hour: Int) -> String {
        var parts = DateComponents()
        parts.hour = hour
        guard let date = Calendar.current.date(from: parts) else { return "\(hour):00" }
        return date.formatted(date: .omitted, time: .shortened)
    }
}

/// A number with what it counts, on Stats and a playlist's Insights.
struct StatTile: View {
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

/// Every month listened in, kept past the 90 days of history: plays, minutes, top song and
/// artist; a month's menu plays or saves its most played songs.
private struct MonthsSection: View {
    @Environment(MusicService.self) private var music
    @Environment(LibraryStore.self) private var library
    let months: [MonthSummary]

    var body: some View {
        if months.count > 1 || library.library.months.count > 0 {
            SectionHeader("Months")
            ForEach(months) { month in
                let songs = library.library.playable(month.songs.map(\.item).filter { $0.videoId != nil })
                let name = month.title
                OptionsButton(name) {
                    Button("Play its top \(songs.count)", systemImage: "play.fill") {
                        music.play(list: songs, startingAt: 0, name: "Top songs, \(name)")
                    }
                    SaveAsPlaylistButton(name: "Top songs, \(name)", items: songs)
                    if let first = month.first, first.item.videoId != nil {
                        Button("Play its first song", systemImage: "1.circle") { music.play(first.item, from: "First song, \(name)") }
                    }
                    ReceiptShareLink(period: name, lines: ListeningReceipt.lines(month.songs), plays: month.plays, minutes: month.minutes).optionShare()
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(name).font(.headline)
                        Text("\(month.plays) plays · \(month.minutes.formatted()) min"
                             + (month.change(in: months).map { " (\($0.changeLabel))" } ?? "")
                             + (month.artists.first.map { " · \($0.name)" } ?? "")
                             + (month.topArtistShare.map { " (\($0)%)" } ?? ""))
                            .font(.subheadline).foregroundStyle(.secondary)
                        if let top = month.songs.first {
                            Text("Top song: \(top.item.title) (\(top.plays)×)").font(.caption).foregroundStyle(.secondary).lineLimit(1)
                        }
                        if let first = month.first {
                            Text("First song: \(first.item.title)").font(.caption).foregroundStyle(.secondary).lineLimit(1)
                        }
                        if let day = month.busiestDay, let date = day.date() {
                            Text("Busiest day: \(date.formatted(.dateTime.month(.abbreviated).day())) · \(day.minutes) min")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 8)
                }
                .buttonStyle(.plain)
                .disabled(songs.isEmpty)
            }
        }
    }
}

extension MonthSummary {
    /// "2026-09" as "September 2026".
    var title: String { firstDay?.formatted(.dateTime.month(.wide).year()) ?? month }
    /// "2026-09" as "September".
    var name: String { firstDay?.formatted(.dateTime.month(.wide)) ?? month }
    /// "2026-09" as "Sep".
    var shortName: String { firstDay?.formatted(.dateTime.month(.abbreviated)) ?? month }

    private var firstDay: Date? { MonthSummary.date(of: month) }
}
