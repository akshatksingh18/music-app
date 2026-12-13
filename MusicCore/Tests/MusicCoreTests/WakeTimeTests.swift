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

    func testUntil() {
        let now = date(12, 22, 30)
        XCTAssertEqual(WakeTime.until(date(13, 7, 0), from: now), "in 8 h 30 min")
        XCTAssertEqual(WakeTime.until(date(12, 23, 15), from: now), "in 45 min")
        XCTAssertEqual(WakeTime.until(date(13, 6, 30), from: now), "in 8 h")
        XCTAssertEqual(WakeTime.until(now.addingTimeInterval(20), from: now), "in 1 min")
    }
}
