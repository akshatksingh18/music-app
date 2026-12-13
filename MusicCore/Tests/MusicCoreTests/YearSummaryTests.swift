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

    func testArtistCardsCountRankSongsAndMonthsOnTop() {
        let months = [
            month("2026-02", [(song("a", "Alpha"), 5), (song("b", "Alpha & Co"), 2), (song("c", "Beta"), 3)]),
            month("2026-01", [(song("c", "Beta"), 4), (song("a", "Alpha"), 1)]),
            month("2025-06", [(song("c", "Beta"), 1)]),
        ]
        let cards = YearSummary(year: 2026, months: months).artistCards(in: months)
        XCTAssertEqual(cards.map(\.name), ["Alpha", "Beta"])
        XCTAssertEqual(cards[0], ArtistCardStats(name: "Alpha", rank: 1, plays: 8, share: 53, songs: ["a", "b"],
                                                 monthsOnTop: 1, since: "2026-01"), "8 of the year's 15 plays")
        XCTAssertEqual(cards[1].songs, ["c"])
        XCTAssertEqual(cards[1].monthsOnTop, 1)
        XCTAssertEqual(cards[1].since, "2025-06", "from every month kept, not only the year's")
        XCTAssertEqual(YearSummary(year: 2026, months: months).artistCards(in: months, limit: 1).count, 1)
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

    func testAllTimeAddsUpEveryMonth() {
        let a = song("a", "Alpha")
        let c = song("c", "Gamma")
        let months = [
            month("2026-11", [(a, 3)]),
            month("2025-12", [(c, 9)]),
            month("2024-02", [(a, 1)]),
            MonthSummary(month: "2023-05"),
        ]
        let all = YearSummary(year: nil, months: months)
        XCTAssertTrue(all.isAllTime)
        XCTAssertEqual(all.plays, 13)
        XCTAssertEqual(all.monthsListened, 3)
        XCTAssertEqual(all.yearsListened, 3)
        XCTAssertEqual(all.since, "2024-02", "an empty month is not where listening began")
        XCTAssertEqual(all.topMonth, "2025-12")
        XCTAssertEqual(all.songs.map { $0.item.videoId }, ["c", "a"])
        XCTAssertEqual(all.songs.map { $0.plays }, [9, 4])
        let one = YearSummary(year: 2026, months: months)
        XCTAssertFalse(one.isAllTime)
        XCTAssertEqual(one.yearsListened, 1)
        XCTAssertEqual(one.since, "2026-11")
        XCTAssertTrue(YearSummary(year: nil, months: []).isEmpty)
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

    func testTimelineAndChange() {
        let a = song("a", "Alpha")
        let c = song("c", "Gamma")
        let months = [
            month("2026-02", [(a, 6)]),
            month("2025-07", [(c, 4)]),
            month("2023-01", [(c, 2)]),
            month("2024-05", []),
        ]
        let timeline = YearSummary.timeline(in: months)
        XCTAssertEqual(timeline.map { $0.year }, [2026, 2025, 2023])
        XCTAssertEqual(timeline.map { $0.artists.first?.name }, ["Alpha", "Gamma", "Gamma"])
        // 18 minutes against 12: up 50%.
        XCTAssertEqual(timeline[0].change(from: timeline[1]), 50)
        // 2024 had no music, so 2025 has nothing to compare with.
        XCTAssertNil(timeline[1].change(from: timeline[2]))
        XCTAssertNil(timeline[2].change(from: nil))
        XCTAssertNil(YearSummary(year: nil, months: months).change(from: timeline[0]))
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
