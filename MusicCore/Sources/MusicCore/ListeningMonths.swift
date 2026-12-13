import Foundation

/// A month of listening, kept after its plays leave the 90 days of history: plays, minutes, the
/// songs and artists played most. Stats → Months lists them.
public struct MonthSummary: Codable, Equatable, Sendable, Identifiable {
    public struct Song: Codable, Equatable, Sendable {
        public var item: MediaItem
        public var plays: Int
    }

    public struct Artist: Codable, Equatable, Sendable {
        public var name: String
        public var plays: Int
    }

    /// "2026-09".
    public var month: String
    public var plays = 0
    public var seconds: Double = 0
    /// Most played first.
    public var songs: [Song] = []
    public var artists: [Artist] = []
    /// The month's first play (Spotify Wrapped's Intro Track); nil when any part of the month
    /// has none (Spotify's imported months, months kept before it was recorded).
    public var first: Play?
    /// Seconds listened on each day of the month, the 1st first (My Deezer Year's calendar); nil
    /// when any part of the month has none (months kept before it was recorded).
    public var days: [Double]? = []

    public static let songLimit = 50
    public static let artistLimit = 20

    public var id: String { month }
    public var minutes: Int { Int(seconds / 60) }

    public init(month: String) {
        self.month = month
    }

    /// Adds plays (all of this month) to the totals and tops.
    public mutating func add(_ newPlays: [Play], calendar: Calendar = .current) {
        guard !newPlays.isEmpty else { return }
        let earliest = newPlays.min { $0.at < $1.at }
        first = plays == 0 ? earliest : Self.earlier(first, earliest)
        days = days.map { Self.adding(newPlays.map { (at: $0.at, seconds: $0.item.duration ?? ListeningStats.assumedSeconds) }, to: $0, calendar: calendar) }
        plays += newPlays.count
        seconds += newPlays.reduce(0) { $0 + ($1.item.duration ?? ListeningStats.assumedSeconds) }
        var songCounts = Dictionary(songs.map { ($0.item.videoId ?? $0.item.id, $0) }, uniquingKeysWith: { a, _ in a })
        var artistCounts = Dictionary(artists.map { (LocalLibrary.normalized($0.name), $0) }, uniquingKeysWith: { a, _ in a })
        for play in newPlays {
            songCounts[play.item.videoId ?? play.item.id, default: Song(item: play.item, plays: 0)].plays += 1
            let name = LocalLibrary.mainArtist(of: play.item)
            let key = LocalLibrary.normalized(name)
            if !key.isEmpty { artistCounts[key, default: Artist(name: name, plays: 0)].plays += 1 }
        }
        songs = Array(songCounts.values.sorted { $0.plays != $1.plays ? $0.plays > $1.plays : $0.item.title < $1.item.title }
            .prefix(Self.songLimit))
        artists = Array(artistCounts.values.sorted { $0.plays != $1.plays ? $0.plays > $1.plays : $0.name < $1.name }
            .prefix(Self.artistLimit))
    }

    /// The month a date falls in, as `month` writes it.
    public static func key(of date: Date, calendar: Calendar) -> String {
        let parts = calendar.dateComponents([.year, .month], from: date)
        let month = parts.month ?? 1
        return "\(parts.year ?? 0)-\(month < 10 ? "0" : "")\(month)"
    }
}

extension LocalLibrary {
    /// Folds plays leaving the history into their months.
    mutating func archive(_ leaving: [Play], calendar: Calendar = .current) {
        guard !leaving.isEmpty else { return }
        let byMonth = Dictionary(grouping: leaving) { MonthSummary.key(of: $0.at, calendar: calendar) }
        for (month, plays) in byMonth {
            if let index = months.firstIndex(where: { $0.month == month }) {
                months[index].add(plays, calendar: calendar)
            } else {
                var summary = MonthSummary(month: month)
                summary.add(plays, calendar: calendar)
                months.append(summary)
            }
        }
        months.sort { $0.month > $1.month }
    }

    /// Every month listened in, newest first: the archived part, Spotify's imported months and
    /// the plays still in history together.
    public func listeningMonths(calendar: Calendar = .current) -> [MonthSummary] {
        var combined = Dictionary(months.map { ($0.month, $0) }, uniquingKeysWith: { a, _ in a })
        for month in spotifyMonths {
            combined[month.month, default: MonthSummary(month: month.month)].merge(month)
        }
        for (month, plays) in Dictionary(grouping: history, by: { MonthSummary.key(of: $0.at, calendar: calendar) }) {
            combined[month, default: MonthSummary(month: month)].add(plays, calendar: calendar)
        }
        return combined.values.sorted { $0.month > $1.month }
    }
}

extension MonthSummary {
    /// The top artist's share of the plays, in percent, from 10 plays up.
    public var topArtistShare: Int? { Self.share(of: artists.first?.plays, in: plays) }

    /// The day listened to most, the earliest on a tie; nil when the days are unknown.
    public var busiestDay: ListeningDay? {
        guard let days, let best = days.indices.max(by: { days[$0] != days[$1] ? days[$0] < days[$1] : $0 > $1 }),
              days[best] > 0 else { return nil }
        return ListeningDay(month: month, day: best + 1, seconds: days[best])
    }

    /// Adds each listen's seconds to its day of the month.
    static func adding(_ listens: [(at: Date, seconds: Double)], to days: [Double], calendar: Calendar) -> [Double] {
        var days = days
        for listen in listens {
            let day = calendar.component(.day, from: listen.at)
            if days.count < day { days += Array(repeating: 0, count: day - days.count) }
            days[day - 1] += listen.seconds
        }
        return days
    }

    /// Two months' days added together; nil when either is unknown.
    static func combined(_ a: [Double]?, _ b: [Double]?) -> [Double]? {
        guard let a, let b else { return nil }
        return (0..<Swift.max(a.count, b.count)).map { (a.indices.contains($0) ? a[$0] : 0) + (b.indices.contains($0) ? b[$0] : 0) }
    }

    /// The earlier of two first plays; nil when either is unknown.
    static func earlier(_ a: Play?, _ b: Play?) -> Play? {
        guard let a, let b else { return nil }
        return b.at < a.at ? b : a
    }

    static func share(of top: Int?, in plays: Int) -> Int? {
        guard plays >= 10, let top, top > 0 else { return nil }
        return Int((Double(top) / Double(plays) * 100).rounded())
    }

    /// Change in minutes against the calendar month before, in percent, from a list of months;
    /// nil when that month is missing or had none.
    public func change(in months: [MonthSummary]) -> Int? {
        guard let parts = Self.parts(of: month) else { return nil }
        let earlierKey = parts.month == 1 ? String(format: "%04d-12", parts.year - 1) : String(format: "%04d-%02d", parts.year, parts.month - 1)
        guard let earlier = months.first(where: { $0.month == earlierKey }), earlier.seconds > 0 else { return nil }
        return Int(((seconds - earlier.seconds) / earlier.seconds * 100).rounded())
    }

    /// Last month, for Home in a month's first week (My Deezer Month); nil later in the month or
    /// when last month had under 10 plays.
    public static func recap(in months: [MonthSummary], now: Date, calendar: Calendar = .current) -> MonthSummary? {
        guard calendar.component(.day, from: now) <= 7,
              let last = calendar.date(byAdding: .month, value: -1, to: now) else { return nil }
        let wanted = Self.key(of: last, calendar: calendar)
        return months.first { $0.month == wanted && $0.plays >= 10 }
    }

    /// The year and month of a "2026-09" key; nil for anything else.
    static func parts(of month: String) -> (year: Int, month: Int)? {
        let parts = month.split(separator: "-").compactMap { Int($0) }
        return parts.count == 2 ? (parts[0], parts[1]) : nil
    }

    /// A day of a "2026-09" month at noon (so a time zone change keeps the day); nil for a bad key.
    public static func date(of month: String, day: Int = 1, calendar: Calendar = .current) -> Date? {
        guard let parts = parts(of: month) else { return nil }
        return calendar.date(from: DateComponents(year: parts.year, month: parts.month, day: day, hour: 12))
    }
}

/// A day of listening: the busiest day of a month or a year.
public struct ListeningDay: Equatable, Sendable {
    /// "2026-09".
    public var month: String
    public var day: Int
    public var seconds: Double

    public var minutes: Int { Int(seconds / 60) }

    public func date(calendar: Calendar = .current) -> Date? {
        MonthSummary.date(of: month, day: day, calendar: calendar)
    }
}
