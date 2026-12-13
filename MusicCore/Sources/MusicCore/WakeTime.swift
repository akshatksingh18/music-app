import Foundation

/// When a wake-up alarm set for a clock time rings: the next such time after now (later today,
/// else tomorrow), and how far off that is ("in 7 h 30 min").
public enum WakeTime {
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
