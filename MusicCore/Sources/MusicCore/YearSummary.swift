import Foundation

/// A year of listening, or all of it (Apple Music Replay's all-time view), from its months
/// (`LocalLibrary.listeningMonths`): plays, minutes, the songs and artists played most, the
/// biggest month and how many months had music. Stats → Your year shows it and shares it as a card.
public struct YearSummary: Equatable, Sendable {
    /// Nil for all time.
    public let year: Int?
    public private(set) var plays = 0
    public private(set) var seconds: Double = 0
    /// Most played first.
    public private(set) var songs: [MonthSummary.Song] = []
    public private(set) var artists: [MonthSummary.Artist] = []
    /// The month with the most minutes ("2026-09").
    public private(set) var topMonth: String?
    public private(set) var monthsListened = 0
    /// The years with music; 1 for a single year.
    public private(set) var yearsListened = 0
    /// The earliest month with music ("2024-03").
    public private(set) var since: String?
    /// The year's first play (Spotify Wrapped's Intro Track): the earliest month's own first,
    /// nil when that month has none (a month from a Spotify import).
    public private(set) var first: Play?
    /// The busiest day of the months that recorded their days.
    public private(set) var busiestDay: ListeningDay?
    /// Whether every month recorded its days, so `busiestDay` is the period's own.
    public private(set) var everyDayKnown = false

    public var minutes: Int { Int(seconds / 60) }
    public var isEmpty: Bool { plays == 0 }
    public var isAllTime: Bool { year == nil }
    /// The top artist's share of the plays, in percent, from 10 plays up.
    public var topArtistShare: Int? { MonthSummary.share(of: artists.first?.plays, in: plays) }

    /// Sums the year's months (every month when `year` is nil). Each month keeps only its top
    /// songs and artists, so a song's count here is what its months' tops recorded.
    public init(year: Int?, months: [MonthSummary]) {
        self.year = year
        let prefix = year.map { "\($0)-" } ?? ""
        let mine = months.filter { $0.month.hasPrefix(prefix) && $0.plays > 0 }
        monthsListened = Set(mine.map(\.month)).count
        yearsListened = Set(mine.map { $0.month.prefix(4) }).count
        since = mine.map(\.month).min()
        plays = mine.reduce(0) { $0 + $1.plays }
        seconds = mine.reduce(0) { $0 + $1.seconds }
        first = mine.min { $0.month < $1.month }?.first
        busiestDay = mine.compactMap(\.busiestDay).max {
            $0.seconds != $1.seconds ? $0.seconds < $1.seconds : ($0.month, $0.day) > ($1.month, $1.day)
        }
        everyDayKnown = !mine.isEmpty && mine.allSatisfy { $0.days != nil }
        topMonth = mine.max { $0.seconds != $1.seconds ? $0.seconds < $1.seconds : $0.month > $1.month }?.month

        var songTotals: [String: MonthSummary.Song] = [:]
        var artistTotals: [String: MonthSummary.Artist] = [:]
        for month in mine {
            for song in month.songs {
                let key = song.item.videoId ?? song.item.id
                songTotals[key, default: MonthSummary.Song(item: song.item, plays: 0)].plays += song.plays
            }
            for artist in month.artists {
                let key = LocalLibrary.normalized(artist.name)
                artistTotals[key, default: MonthSummary.Artist(name: artist.name, plays: 0)].plays += artist.plays
            }
        }
        songs = Array(songTotals.values.sorted { $0.plays != $1.plays ? $0.plays > $1.plays : $0.item.title < $1.item.title }
            .prefix(MonthSummary.songLimit))
        artists = Array(artistTotals.values.sorted { $0.plays != $1.plays ? $0.plays > $1.plays : $0.name < $1.name }
            .prefix(MonthSummary.artistLimit))
    }

    /// Years with any listening, newest first.
    public static func years(in months: [MonthSummary]) -> [Int] {
        Set(months.filter { $0.plays > 0 }.compactMap { Int($0.month.prefix(4)) }).sorted(by: >)
    }

    /// Each year with music, newest first (Spotify Wrapped's Time Machine): All time's Year by
    /// year list.
    public static func timeline(in months: [MonthSummary]) -> [YearSummary] {
        years(in: months).map { YearSummary(year: $0, months: months) }
    }

    /// Minutes against the year just before, in percent; nil when that year is not the one
    /// before or had no music.
    public func change(from earlier: YearSummary?) -> Int? {
        guard let year, let earlier, earlier.year == year - 1, earlier.seconds > 0 else { return nil }
        return Int(((seconds - earlier.seconds) / earlier.seconds * 100).rounded())
    }
}

/// A song's plays in one month: Your year's top-song journey.
public struct MonthPlays: Equatable, Sendable, Identifiable {
    /// "2026-09".
    public var month: String
    public var plays: Int

    public var id: String { month }
}

extension YearSummary {
    /// A song's plays in each month of a year that had music, oldest first (Wrapped's Top Song
    /// Journey). A month counts the song only while it was in that month's top songs.
    public static func journey(of item: MediaItem, year: Int, in months: [MonthSummary]) -> [MonthPlays] {
        let key = item.videoId ?? item.id
        var plays: [String: Int] = [:]
        for month in months where month.month.hasPrefix("\(year)-") && month.plays > 0 {
            plays[month.month, default: 0] += month.songs.first { ($0.item.videoId ?? $0.item.id) == key }?.plays ?? 0
        }
        return plays.map { MonthPlays(month: $0.key, plays: $0.value) }.sorted { $0.month < $1.month }
    }
}

/// A top artist's numbers for a share card (Spotify Wrapped's Top Artist Trading Cards).
public struct ArtistCardStats: Equatable, Sendable {
    public var name: String
    /// 1 for the period's top artist.
    public var rank: Int
    public var plays: Int
    /// Their share of the period's plays, in percent.
    public var share: Int
    /// Their songs played most in the period, up to three.
    public var songs: [String]
    /// The period's months with them as the top artist.
    public var monthsOnTop: Int
    /// The earliest month kept with them among its top artists ("2024-03").
    public var since: String?
}

extension YearSummary {
    /// Cards for the period's top artists, most played first; `months` is every month kept.
    public func artistCards(in months: [MonthSummary], limit: Int = 5) -> [ArtistCardStats] {
        let prefix = year.map { "\($0)-" } ?? ""
        let mine = months.filter { $0.month.hasPrefix(prefix) && $0.plays > 0 }
        return artists.prefix(limit).enumerated().map { index, artist in
            let key = LocalLibrary.normalized(artist.name)
            let theirs = songs.filter { LocalLibrary.normalized(LocalLibrary.mainArtist(of: $0.item)) == key }
            return ArtistCardStats(
                name: artist.name, rank: index + 1, plays: artist.plays,
                share: plays > 0 ? Int((Double(artist.plays) / Double(plays) * 100).rounded()) : 0,
                songs: theirs.prefix(3).map(\.item.title),
                monthsOnTop: mine.filter { $0.artists.first.map { LocalLibrary.normalized($0.name) } == key }.count,
                since: months.filter { $0.artists.contains { LocalLibrary.normalized($0.name) == key } }.map(\.month).min())
        }
    }
}
