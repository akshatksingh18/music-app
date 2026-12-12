import Foundation
import XCTest
@testable import MusicCore

/// Songs first played in a period (Stats' New songs, Home's New finds) and the week's count.
final class NewSongsTests: XCTestCase {
    private let utc: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()

    /// 2027-01-01 00:00 UTC.
    private let now = Date(timeIntervalSince1970: 1_798_761_600)

    private func song(_ id: String) -> MediaItem {
        MediaItem(kind: .song, title: id, artist: "Amy", videoId: id, duration: 180)
    }

    private func play(_ id: String, daysAgo: Double) -> Play {
        Play(item: song(id), at: now.addingTimeInterval(-daysAgo * 86_400))
    }

    func testSongsFirstPlayedInThePeriodMostPlayedFirst() {
        var library = LocalLibrary()
        // Newest first, as the history is kept.
        library.history = [
            play("new2", daysAgo: 1), play("old", daysAgo: 1), play("new1", daysAgo: 2),
            play("new2", daysAgo: 3), play("new3", daysAgo: 4), play("old", daysAgo: 20),
        ]
        let found = library.newSongs(days: 7, now: now, calendar: utc)
        XCTAssertEqual(found.map(\.item.videoId), ["new2", "new1", "new3"])
        XCTAssertEqual(found.first?.plays, 2)
        XCTAssertEqual(library.newSongs(days: 7, now: now, calendar: utc, limit: 1).count, 1)
    }

    func testKeptMonthsCountAsKnownAndNothingEarlierGivesNone() {
        var library = LocalLibrary()
        library.history = [play("a", daysAgo: 1), play("b", daysAgo: 2)]
        XCTAssertTrue(library.newSongs(days: 7, now: now, calendar: utc).isEmpty, "nothing earlier to compare with")
        var month = MonthSummary(month: "2026-06")
        month.add([play("a", daysAgo: 200)])
        library.months = [month]
        XCTAssertEqual(library.newSongs(days: 7, now: now, calendar: utc).map(\.item.videoId), ["b"])
    }

    func testTheWeekCountsItsNewSongs() {
        let history = [play("a", daysAgo: 1), play("b", daysAgo: 1), play("b", daysAgo: 2), play("a", daysAgo: 10)]
        XCTAssertEqual(WeeklyRecap(history: history, now: now, calendar: utc).newSongs, 1)
        XCTAssertEqual(WeeklyRecap(history: Array(history.prefix(3)), now: now, calendar: utc).newSongs, 0,
                       "a first week has nothing to compare with")
    }
}
