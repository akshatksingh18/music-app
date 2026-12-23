import Foundation

/// The last 13 weeks of listening, a column a week and a square a day, shaded by minutes. That
/// is at most 91 days, which the plays kept (90 days) fill.
public struct ListeningCalendar: Equatable, Sendable {
    public static let weekCount = 13

    /// Weeks oldest first, each from the calendar's first weekday; this week stops today.
    public private(set) var weeks: [[DayPlays]] = []
    /// The minutes of the day listened to most.
    public private(set) var most = 0
    /// Days with at least one play.
    public private(set) var daysPlayed = 0

    public init(history: [Play], now: Date, calendar: Calendar = .current) {
        let today = calendar.startOfDay(for: now)
        let intoWeek = (calendar.component(.weekday, from: today) - calendar.firstWeekday + 7) % 7
        guard let start = calendar.date(byAdding: .day, value: -intoWeek - (Self.weekCount - 1) * 7, to: today) else { return }
        var plays: [Date: (count: Int, seconds: Double)] = [:]
        for play in history where play.at >= start && play.at <= now {
            let day = calendar.startOfDay(for: play.at)
            let sofar = plays[day] ?? (0, 0)
            plays[day] = (sofar.count + 1, sofar.seconds + (play.item.duration ?? ListeningStats.assumedSeconds))
        }
        for week in 0..<Self.weekCount {
            weeks.append((0..<7).compactMap { weekday in
                guard let date = calendar.date(byAdding: .day, value: week * 7 + weekday, to: start) else { return nil }
                let day = calendar.startOfDay(for: date)
                guard day <= today else { return nil }
                let found = plays[day] ?? (0, 0)
                return DayPlays(day: day, plays: found.count, minutes: Int((found.seconds / 60).rounded()))
            })
        }
        most = weeks.joined().map(\.minutes).max() ?? 0
        daysPlayed = weeks.joined().filter { $0.plays > 0 }.count
    }

    /// How dark a day's square is: 0 for no plays, 1 to 4 by its share of the busiest day.
    public func level(of day: DayPlays) -> Int {
        guard day.plays > 0 else { return 0 }
        guard most > 0 else { return 1 }
        return min(max(Int((Double(day.minutes) / Double(most) * 4).rounded(.up)), 1), 4)
    }

    /// The songs played on a day, each once, in the order they were first played.
    public static func songs(on day: Date, history: [Play], calendar: Calendar = .current) -> [MediaItem] {
        var seen = Set<String>()
        return history.reversed().filter { calendar.isDate($0.at, inSameDayAs: day) }.map(\.item)
            .filter { $0.videoId.map { seen.insert($0).inserted } ?? false }
    }
}
