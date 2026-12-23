import Foundation
import XCTest
@testable import MusicCore

/// Stats' calendar of the last 13 weeks.
final class ListeningCalendarTests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/New_York")!
        calendar.firstWeekday = 1
        return calendar
    }

    /// Wednesday 23 December 2026, 3 pm; the clocks changed on 1 November.
    private var now: Date { date(2026, 12, 23, 15) }

    private func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
    }

    private func play(_ id: String, _ at: Date, minutes: Double = 4) -> Play {
        Play(item: MediaItem(kind: .song, title: id, artist: "Mira", videoId: id, duration: minutes * 60), at: at)
    }

    func testThirteenWeeksEndingToday() {
        let found = ListeningCalendar(history: [], now: now, calendar: calendar)
        XCTAssertEqual(found.weeks.count, 13)
        XCTAssertTrue(found.weeks.dropLast().allSatisfy { $0.count == 7 })
        XCTAssertEqual(found.weeks.last?.count, 4, "Sunday to Wednesday")
        XCTAssertEqual(found.weeks.last?.last?.day, date(2026, 12, 23, 0))
        XCTAssertEqual(found.weeks.first?.first?.day, date(2026, 9, 27, 0))
        XCTAssertTrue(found.weeks.joined().allSatisfy { $0.day == calendar.startOfDay(for: $0.day) }, "also across the clock change")
        XCTAssertEqual(found.daysPlayed, 0)
    }

    func testShadesByShareOfTheBusiestDay() {
        let busy = date(2026, 12, 22, 9), light = date(2026, 12, 21, 23)
        let history = [play("d", now)] + (0..<10).map { play("b\($0)", busy.addingTimeInterval(Double(-$0))) }
            + [play("l", light, minutes: 20), play("old", date(2026, 9, 26, 12))]
        let found = ListeningCalendar(history: history, now: now, calendar: calendar)
        let days = Dictionary(uniqueKeysWithValues: found.weeks.joined().map { ($0.day, $0) })
        XCTAssertEqual(found.daysPlayed, 3, "older plays are left out")
        XCTAssertEqual(found.most, 40)
        XCTAssertEqual(found.level(of: days[calendar.startOfDay(for: busy)]!), 4)
        XCTAssertEqual(found.level(of: days[calendar.startOfDay(for: light)]!), 2)
        XCTAssertEqual(found.level(of: days[calendar.startOfDay(for: now)]!), 1)
        XCTAssertEqual(found.level(of: days[date(2026, 12, 20, 0)]!), 0)
    }

    func testADaysSongsOnceInOrder() {
        let day = date(2026, 12, 22, 9)
        let history = [play("x", now), play("a", day.addingTimeInterval(200)), play("b", day.addingTimeInterval(100)), play("a", day)]
        XCTAssertEqual(ListeningCalendar.songs(on: day, history: history, calendar: calendar).compactMap(\.videoId), ["a", "b"])
    }
}
