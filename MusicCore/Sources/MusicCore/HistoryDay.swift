import Foundation

/// One day of the listening history (Spotify's days), its plays with their places in the whole.
public struct HistoryDay: Identifiable, Sendable {
    public struct Entry: Identifiable, Sendable {
        /// The play's place in the whole history.
        public let id: Int
        public let play: Play
    }

    /// The day's start.
    public let id: Date
    public internal(set) var entries: [Entry]

    /// The history (newest first) by day, in its own order.
    public static func days(of history: [Play], calendar: Calendar = .current) -> [HistoryDay] {
        var days: [HistoryDay] = []
        for (index, play) in history.enumerated() {
            let day = calendar.startOfDay(for: play.at)
            let entry = Entry(id: index, play: play)
            if days.last?.id == day {
                days[days.count - 1].entries.append(entry)
            } else {
                days.append(HistoryDay(id: day, entries: [entry]))
            }
        }
        return days
    }
}
