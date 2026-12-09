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
