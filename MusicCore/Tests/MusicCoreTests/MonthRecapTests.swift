import XCTest
@testable import MusicCore

/// Home's Your month: last month, in the first week of the next.
final class MonthRecapTests: XCTestCase {
    func testLastMonthShowsInTheFirstWeekOnly() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        func day(_ y: Int, _ m: Int, _ d: Int) -> Date { calendar.date(from: DateComponents(year: y, month: m, day: d, hour: 12))! }
        var november = MonthSummary(month: "2026-11")
        november.plays = 40
        var december = MonthSummary(month: "2025-12")
        december.plays = 12
        var quiet = MonthSummary(month: "2026-10")
        quiet.plays = 9
        let months = [november, quiet, december]

        XCTAssertEqual(MonthSummary.recap(in: months, now: day(2026, 12, 3), calendar: calendar)?.month, "2026-11")
        XCTAssertEqual(MonthSummary.recap(in: months, now: day(2026, 12, 7), calendar: calendar)?.month, "2026-11")
        XCTAssertNil(MonthSummary.recap(in: months, now: day(2026, 12, 8), calendar: calendar), "the first week only")
        XCTAssertNil(MonthSummary.recap(in: months, now: day(2026, 11, 2), calendar: calendar), "under 10 plays")
        XCTAssertEqual(MonthSummary.recap(in: months, now: day(2026, 1, 1), calendar: calendar)?.month, "2025-12", "across a year")
        XCTAssertNil(MonthSummary.recap(in: [], now: day(2026, 12, 1), calendar: calendar))
    }
}
