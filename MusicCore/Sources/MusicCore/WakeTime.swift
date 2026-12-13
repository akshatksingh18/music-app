import Foundation

/// When a wake-up alarm set for a clock time rings: the next such time after now (later today,
/// else tomorrow, or on the next of its weekdays when it repeats), and how far off that is
/// ("in 7 h 30 min").
public enum WakeTime {
    /// The next time on one of `days` (Calendar weekdays, 1 is Sunday); every day when empty.
    public static func next(hour: Int, minute: Int, days: Set<Int>, after now: Date, calendar: Calendar = .current) -> Date {
        let first = next(hour: hour, minute: minute, after: now, calendar: calendar)
        guard !days.isEmpty else { return first }
        for offset in 0..<7 {
            guard let date = calendar.date(byAdding: .day, value: offset, to: first) else { break }
            if days.contains(calendar.component(.weekday, from: date)) { return date }
        }
        return first
    }

    /// Weekdays stored as text ("2,3,4,5,6"), and back; anything else is dropped.
    public static func days(from text: String) -> Set<Int> {
        Set(text.split(separator: ",").compactMap { Int($0) }.filter { (1...7).contains($0) })
    }

    public static func text(of days: Set<Int>) -> String {
        days.sorted().map(String.init).joined(separator: ",")
    }

    /// "Weekdays", "Weekends", "Every day", or the days' short names in the week's order
    /// ("Mon, Wed, Fri"); empty when it does not repeat.
    public static func label(of days: Set<Int>, calendar: Calendar = .current) -> String {
        switch days {
        case []: return ""
        case Set(1...7): return "Every day"
        case [2, 3, 4, 5, 6]: return "Weekdays"
        case [1, 7]: return "Weekends"
        default:
            let names = calendar.shortWeekdaySymbols
            return order(calendar).filter(days.contains).map { names[$0 - 1] }.joined(separator: ", ")
        }
    }

    /// The week's days starting from the calendar's first weekday (Sunday or Monday).
    public static func order(_ calendar: Calendar = .current) -> [Int] {
        (0..<7).map { (calendar.firstWeekday - 1 + $0) % 7 + 1 }
    }

    public static func next(hour: Int, minute: Int, after now: Date, calendar: Calendar = .current) -> Date {
        var parts = calendar.dateComponents([.year, .month, .day], from: now)
        parts.hour = hour
        parts.minute = minute
        parts.second = 0
        let today = calendar.date(from: parts) ?? now
        return today > now ? today : calendar.date(byAdding: .day, value: 1, to: today) ?? today
    }

    /// "in 7 h 30 min", "in 45 min", "in 8 h"; under a minute reads "in 1 min".
    public static func until(_ date: Date, from now: Date) -> String {
        let minutes = max(1, Int((date.timeIntervalSince(now) / 60).rounded(.up)))
        let (hours, rest) = minutes.quotientAndRemainder(dividingBy: 60)
        switch (hours, rest) {
        case (0, _): return "in \(rest) min"
        case (_, 0): return "in \(hours) h"
        default: return "in \(hours) h \(rest) min"
        }
    }
}
