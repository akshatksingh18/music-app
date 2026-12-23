import Foundation
import XCTest
@testable import MusicCore

/// The sleep timer that starts by itself: the night hours, past midnight too, and a night it
/// was turned off in.
final class BedtimeTests: XCTestCase {
    private var calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()

    private func at(_ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2027, month: 3, day: day, hour: hour, minute: minute))!
    }

    func testNightPastMidnight() {
        let bedtime = Bedtime(start: 22 * 60 + 30, end: 5 * 60)
        XCTAssertNil(bedtime.night(at: at(10, 22, 29), calendar: calendar))
        XCTAssertEqual(bedtime.night(at: at(10, 22, 30), calendar: calendar), at(10, 22, 30))
        XCTAssertEqual(bedtime.night(at: at(11, 4, 59), calendar: calendar), at(10, 22, 30), "still last evening's night")
        XCTAssertNil(bedtime.night(at: at(11, 5), calendar: calendar))
    }

    func testHoursWithinADayAndNoHours() {
        let nap = Bedtime(start: 13 * 60, end: 15 * 60)
        XCTAssertEqual(nap.night(at: at(10, 14), calendar: calendar), at(10, 13))
        XCTAssertNil(nap.night(at: at(10, 15), calendar: calendar))
        XCTAssertNil(Bedtime(start: 600, end: 600).night(at: at(10, 10), calendar: calendar))
    }

    func testTurnedOffStaysOffThatNightOnly() {
        let bedtime = Bedtime(start: 22 * 60, end: 5 * 60)
        XCTAssertTrue(bedtime.starts(at: at(10, 23), turnedOff: nil, calendar: calendar))
        XCTAssertFalse(bedtime.starts(at: at(11, 1), turnedOff: at(10, 23), calendar: calendar))
        XCTAssertTrue(bedtime.starts(at: at(11, 23), turnedOff: at(10, 23), calendar: calendar))
        XCTAssertTrue(bedtime.starts(at: at(10, 23), turnedOff: at(10, 20), calendar: calendar), "off before the night began")
        XCTAssertFalse(bedtime.starts(at: at(10, 12), turnedOff: nil, calendar: calendar))
    }
}
