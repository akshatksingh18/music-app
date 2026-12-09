import Foundation
import XCTest
@testable import MusicCore

/// A song's play count line for its menu (synthetic plays, UTC calendar).
final class PlayCountTests: XCTestCase {
    /// 2027-01-10 18:00 UTC, a Sunday.
    private let now = Date(timeIntervalSince1970: 1_799_604_000)
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }

    private func play(_ id: String, daysAgo: Double) -> Play {
        Play(item: MediaItem(kind: .song, title: id, videoId: id), at: now.addingTimeInterval(-daysAgo * 86_400))
    }

    func testCountsAndTheLastPlay() {
        let history = [play("a", daysAgo: 0.1), play("b", daysAgo: 1), play("a", daysAgo: 3), play("a", daysAgo: 20)]
        let count = PlayCount(of: "a", in: history)
        XCTAssertEqual(count.count, 3)
        XCTAssertEqual(count.line(now: now, calendar: calendar), "Played 3 times · last today")
        XCTAssertEqual(PlayCount(of: "b", in: history).line(now: now, calendar: calendar), "Played once · last yesterday")
        XCTAssertNil(PlayCount(of: "z", in: history).line(now: now, calendar: calendar))
        XCTAssertNil(PlayCount(of: nil, in: history).line(now: now, calendar: calendar))
    }

    func testOlderPlaysNameTheDayThenTheDate() {
        XCTAssertEqual(PlayCount(of: "a", in: [play("a", daysAgo: 3)]).line(now: now, calendar: calendar), "Played once · last on Thursday")
        XCTAssertEqual(PlayCount(of: "a", in: [play("a", daysAgo: 20)]).line(now: now, calendar: calendar), "Played once · last on 21 Dec")
    }
}
