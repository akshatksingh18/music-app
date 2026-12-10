import Foundation
import XCTest
@testable import MusicCore

/// Your year: the months of a year added up.
final class YearSummaryTests: XCTestCase {
    private let utc: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()

    private func song(_ id: String, _ artist: String) -> MediaItem {
        MediaItem(kind: .song, title: id, artist: artist, videoId: id, duration: 180)
    }

    private func month(_ key: String, _ plays: [(MediaItem, Int)]) -> MonthSummary {
        var summary = MonthSummary(month: key)
        let date = Date(timeIntervalSince1970: 0)
        summary.add(plays.flatMap { item, count in Array(repeating: Play(item: item, at: date), count: count) })
        return summary
    }

    func testAYearAddsUpItsMonthsOnly() {
        let a = song("a", "Alpha")
        let b = song("b", "Beta feat. Alpha")
        let c = song("c", "Gamma")
        let months = [
            month("2026-11", [(a, 3), (b, 1)]),
            month("2026-03", [(b, 4), (c, 2)]),
            month("2025-12", [(c, 9)]),
        ]
        let year = YearSummary(year: 2026, months: months)
        XCTAssertEqual(year.plays, 10)
        XCTAssertEqual(year.minutes, 30)
        XCTAssertEqual(year.monthsListened, 2)
        XCTAssertEqual(year.topMonth, "2026-03")
        XCTAssertEqual(year.songs.map { $0.item.videoId }, ["b", "a", "c"])
        XCTAssertEqual(year.songs.map { $0.plays }, [5, 3, 2])
        XCTAssertEqual(year.artists.map { $0.name }, ["Beta", "Alpha", "Gamma"])
        XCTAssertEqual(year.artists.map { $0.plays }, [5, 3, 2])
        XCTAssertFalse(year.isEmpty)
    }

    func testEmptyYearsAndTheYearList() {
        let months = [month("2026-01", [(song("a", "Alpha"), 1)]), month("2024-05", [(song("b", "Beta"), 2)]), MonthSummary(month: "2023-02")]
        XCTAssertTrue(YearSummary(year: 2025, months: months).isEmpty)
        XCTAssertNil(YearSummary(year: 2025, months: months).topMonth)
        XCTAssertEqual(YearSummary.years(in: months), [2026, 2024])
    }

    func testHistoryStillInTheNinetyDaysCountsThroughListeningMonths() {
        var library = LocalLibrary()
        let now = Date(timeIntervalSince1970: 1_796_000_000) // November 2026
        library.history = [Play(item: song("a", "Alpha"), at: now), Play(item: song("a", "Alpha"), at: now)]
        library.months = [month("2026-01", [(song("b", "Beta"), 1)])]
        let year = YearSummary(year: 2026, months: library.listeningMonths(calendar: utc))
        XCTAssertEqual(year.plays, 3)
        XCTAssertEqual(year.songs.first?.item.videoId, "a")
    }
}

/// Liked songs → Not played yet.
final class NotPlayedYetTests: XCTestCase {
    func testSongsWithAPlayInHistoryOrAMonthAreLeftOut() {
        let song = { (id: String) in MediaItem(kind: .song, title: id, artist: "Alpha", videoId: id) }
        var library = LocalLibrary()
        library.history = [Play(item: song("recent"), at: Date())]
        var month = MonthSummary(month: "2026-01")
        month.add([Play(item: song("january"), at: Date())])
        library.months = [month]
        let liked = [song("new"), song("recent"), song("january"), song("imported"), MediaItem(kind: .album, title: "No ID")]
        XCTAssertEqual(library.notPlayedYet(liked).compactMap { $0.videoId }, ["new", "imported"])
        XCTAssertEqual(library.notPlayedYet([]), [])
    }
}
