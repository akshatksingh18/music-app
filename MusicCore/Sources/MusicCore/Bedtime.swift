import Foundation

/// The sleep timer that starts by itself (Settings → Playback): music that starts in the chosen
/// night hours pauses after the chosen minutes. Turning the timer off keeps it off for the rest
/// of that night.
public struct Bedtime: Equatable, Sendable {
    /// Minutes after midnight; a night may pass midnight (22:00 to 05:00).
    public var start: Int
    public var end: Int

    public init(start: Int, end: Int) {
        self.start = start
        self.end = end
    }

    /// When the night `now` is in began, or nil outside the hours. The same start and end is no
    /// night at all.
    public func night(at now: Date, calendar: Calendar = .current) -> Date? {
        guard start != end else { return nil }
        let clock = calendar.dateComponents([.hour, .minute], from: now)
        let minute = (clock.hour ?? 0) * 60 + (clock.minute ?? 0)
        let today = calendar.startOfDay(for: now)
        let evening: Date
        if start < end {
            guard minute >= start, minute < end else { return nil }
            evening = today
        } else if minute >= start {
            evening = today
        } else if minute < end {
            evening = calendar.date(byAdding: .day, value: -1, to: today) ?? today
        } else {
            return nil
        }
        return calendar.date(bySettingHour: start / 60, minute: start % 60, second: 0, of: evening) ?? evening
    }

    /// Whether a song starting now starts the timer. `turnedOff` is when Akshat last turned a
    /// timer off: a night it falls in is left alone.
    public func starts(at now: Date, turnedOff: Date?, calendar: Calendar = .current) -> Bool {
        guard let night = night(at: now, calendar: calendar) else { return false }
        guard let turnedOff else { return true }
        return turnedOff < night || turnedOff > now
    }
}
