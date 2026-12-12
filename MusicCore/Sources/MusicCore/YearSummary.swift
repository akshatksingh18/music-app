import Foundation

/// A year of listening from its months (`LocalLibrary.listeningMonths`): plays, minutes, the
/// songs and artists played most, the biggest month and how many months had music. Stats →
/// Your year shows it and shares it as a card.
public struct YearSummary: Equatable, Sendable {
    public let year: Int
    public private(set) var plays = 0
    public private(set) var seconds: Double = 0
    /// Most played first.
    public private(set) var songs: [MonthSummary.Song] = []
    public private(set) var artists: [MonthSummary.Artist] = []
    /// The month with the most minutes ("2026-09").
    public private(set) var topMonth: String?
    public private(set) var monthsListened = 0
    /// The year's first play (Spotify Wrapped's Intro Track): the earliest month's own first,
    /// nil when that month has none (a month from a Spotify import).
    public private(set) var first: Play?

    public var minutes: Int { Int(seconds / 60) }
    public var isEmpty: Bool { plays == 0 }
    /// The top artist's share of the plays, in percent, from 10 plays up.
    public var topArtistShare: Int? { MonthSummary.share(of: artists.first?.plays, in: plays) }

    /// Sums the year's months. Each month keeps only its top songs and artists, so a song's
    /// count here is what its months' tops recorded.
    public init(year: Int, months: [MonthSummary]) {
        self.year = year
        let prefix = "\(year)-"
        let mine = months.filter { $0.month.hasPrefix(prefix) && $0.plays > 0 }
        monthsListened = Set(mine.map(\.month)).count
        plays = mine.reduce(0) { $0 + $1.plays }
        seconds = mine.reduce(0) { $0 + $1.seconds }
        first = mine.min { $0.month < $1.month }?.first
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
}
