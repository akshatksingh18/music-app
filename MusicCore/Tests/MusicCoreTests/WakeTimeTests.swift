import XCTest
@testable import MusicCore

final class WakeTimeTests: XCTestCase {
    private var calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()

    private func date(_ day: Int, _ hour: Int, _ minute: Int) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour, minute: minute))!
    }

    func testNextIsLaterTodayOrTomorrow() {
        let evening = date(12, 22, 30)
        XCTAssertEqual(WakeTime.next(hour: 7, minute: 0, after: evening, calendar: calendar), date(13, 7, 0))
        XCTAssertEqual(WakeTime.next(hour: 23, minute: 15, after: evening, calendar: calendar), date(12, 23, 15))
        // The same minute has passed: tomorrow.
        XCTAssertEqual(WakeTime.next(hour: 22, minute: 30, after: evening, calendar: calendar), date(13, 22, 30))
        // Across a month's end.
        XCTAssertEqual(WakeTime.next(hour: 6, minute: 45, after: date(31, 23, 0), calendar: calendar),
                       calendar.date(from: DateComponents(year: 2027, month: 1, day: 1, hour: 6, minute: 45))!)
    }

    func testRepeatingDays() {
        // December 12, 2026 is a Saturday.
        let saturday = date(12, 22, 30)
        XCTAssertEqual(WakeTime.next(hour: 7, minute: 0, days: [2, 3, 4, 5, 6], after: saturday, calendar: calendar), date(14, 7, 0))
        XCTAssertEqual(WakeTime.next(hour: 23, minute: 0, days: [7], after: saturday, calendar: calendar), date(12, 23, 0))
        XCTAssertEqual(WakeTime.next(hour: 22, minute: 0, days: [7], after: saturday, calendar: calendar), date(19, 22, 0))
        XCTAssertEqual(WakeTime.next(hour: 7, minute: 0, days: [], after: saturday, calendar: calendar), date(13, 7, 0))
    }

    func testDaysTextAndLabel() {
        XCTAssertEqual(WakeTime.days(from: "2,3,x,9,6"), [2, 3, 6])
        XCTAssertEqual(WakeTime.text(of: [6, 2, 4]), "2,4,6")
        XCTAssertEqual(WakeTime.label(of: [2, 3, 4, 5, 6], calendar: calendar), "Weekdays")
        XCTAssertEqual(WakeTime.label(of: [1, 7], calendar: calendar), "Weekends")
        XCTAssertEqual(WakeTime.label(of: Set(1...7), calendar: calendar), "Every day")
        XCTAssertEqual(WakeTime.label(of: [], calendar: calendar), "")
        XCTAssertEqual(WakeTime.label(of: [6, 2, 4], calendar: calendar), "Mon, Wed, Fri")
        var monday = calendar
        monday.firstWeekday = 2
        XCTAssertEqual(WakeTime.order(monday), [2, 3, 4, 5, 6, 7, 1])
        XCTAssertEqual(WakeTime.label(of: [1, 2], calendar: monday), "Mon, Sun")
    }

    func testUntil() {
        let now = date(12, 22, 30)
        XCTAssertEqual(WakeTime.until(date(13, 7, 0), from: now), "in 8 h 30 min")
        XCTAssertEqual(WakeTime.until(date(12, 23, 15), from: now), "in 45 min")
        XCTAssertEqual(WakeTime.until(date(13, 6, 30), from: now), "in 8 h")
        XCTAssertEqual(WakeTime.until(now.addingTimeInterval(20), from: now), "in 1 min")
    }
}
