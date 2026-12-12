import Foundation

/// A song's plays on this phone (the 90 days of history kept), for its menu: "Played 14 times ·
/// last on Monday".
public struct PlayCount: Equatable, Sendable {
    public var count: Int
    public var last: Date?

    public init(count: Int, last: Date?) {
        self.count = count
        self.last = last
    }

    /// Counts the plays of a song in the history (newest first).
    public init(of videoId: String?, in history: [Play]) {
        guard let videoId else {
            self.init(count: 0, last: nil)
            return
        }
        let plays = history.filter { $0.item.videoId == videoId }
        self.init(count: plays.count, last: plays.map(\.at).max())
    }

    /// The menu line, or nil when the song was not played in the history kept.
    public func line(now: Date, calendar: Calendar = .current) -> String? {
        guard count > 0, let last else { return nil }
        let times = count == 1 ? "Played once" : "Played \(count) times"
        return times + " · last " + Self.when(last, now: now, calendar: calendar)
    }

    /// "today", "yesterday", "on Monday" within the week, else "on 3 Nov".
    static func when(_ date: Date, now: Date, calendar: Calendar) -> String {
        if calendar.isDate(date, inSameDayAs: now) { return "today" }
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: now), calendar.isDate(date, inSameDayAs: yesterday) {
            return "yesterday"
        }
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: date), to: calendar.startOfDay(for: now)).day ?? 99
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.locale = Locale(identifier: "en_GB")
        formatter.dateFormat = days < 7 ? "EEEE" : "d MMM"
        return "on " + formatter.string(from: date)
    }
}

extension LocalLibrary {
    /// Each song's plays across every month kept (history, older months, a Spotify import), by
    /// video ID; a month keeps its top 50 songs.
    public func playCounts(calendar: Calendar = .current) -> [String: Int] {
        var counts: [String: Int] = [:]
        for month in listeningMonths(calendar: calendar) {
            for song in month.songs {
                if let videoId = song.item.videoId { counts[videoId, default: 0] += song.plays }
            }
        }
        return counts
    }

    /// A list sorted by plays, most first; songs with as many plays keep their order.
    public func mostPlayedFirst(_ items: [MediaItem], calendar: Calendar = .current) -> [MediaItem] {
        let counts = playCounts(calendar: calendar)
        return items.enumerated().sorted { lhs, rhs in
            let left = lhs.element.videoId.flatMap { counts[$0] } ?? 0
            let right = rhs.element.videoId.flatMap { counts[$0] } ?? 0
            return left != right ? left > right : lhs.offset < rhs.offset
        }.map(\.element)
    }
}

extension LocalLibrary {
    /// A list with the songs played last first (from the 90 days kept); songs not played since
    /// keep their order after them.
    public func recentlyPlayedFirst(_ items: [MediaItem]) -> [MediaItem] {
        var rank: [String: Int] = [:]
        for (index, play) in history.enumerated() {
            if let videoId = play.item.videoId, rank[videoId] == nil { rank[videoId] = index }
        }
        return items.enumerated().sorted { lhs, rhs in
            let left = lhs.element.videoId.flatMap { rank[$0] } ?? Int.max
            let right = rhs.element.videoId.flatMap { rank[$0] } ?? Int.max
            return left != right ? left < right : lhs.offset < rhs.offset
        }.map(\.element)
    }
}
