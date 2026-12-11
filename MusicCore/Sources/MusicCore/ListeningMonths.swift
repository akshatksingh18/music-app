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

    public static let songLimit = 50
    public static let artistLimit = 20

    public var id: String { month }
    public var minutes: Int { Int(seconds / 60) }

    public init(month: String) {
        self.month = month
    }

    /// Adds plays (all of this month) to the totals and tops.
    public mutating func add(_ newPlays: [Play]) {
        guard !newPlays.isEmpty else { return }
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
                months[index].add(plays)
            } else {
                var summary = MonthSummary(month: month)
                summary.add(plays)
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
            combined[month, default: MonthSummary(month: month)].add(plays)
        }
        return combined.values.sorted { $0.month > $1.month }
    }
}
