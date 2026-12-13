import Foundation
import XCTest
@testable import MusicCore

final class MilestoneTests: XCTestCase {
    private func song(_ id: String, _ artist: String, minutes: Double = 3) -> MediaItem {
        MediaItem(kind: .song, title: id, artist: artist, videoId: id, duration: minutes * 60)
    }

    private func month(_ key: String, _ plays: [(MediaItem, Int)]) -> MonthSummary {
        var summary = MonthSummary(month: key)
        let date = Date(timeIntervalSince1970: 0)
        summary.add(plays.flatMap { item, count in Array(repeating: Play(item: item, at: date), count: count) })
        return summary
    }

    func testMilestonesArePassedInTheirMonthNewestFirst() {
        let a = song("a", "Alpha")
        let b = song("b", "Beta")
        let months = [
            month("2026-03", [(a, 30), (b, 30)]),
            month("2026-01", [(a, 20)]),
            month("2026-02", []),
        ]
        let found = Milestone.all(in: months)
        XCTAssertEqual(found.map { $0.title }, [
            "50 plays of Alpha",
            "50 plays of a",
            "25 plays of a",
            "25 plays of b",
        ])
        XCTAssertEqual(Set(found.map { $0.month }), ["2026-03"])
    }

    func testMinutesAndBigJumps() {
        // 400 plays of 3 minutes: 1,200 minutes and 400 plays in one month.
        let a = song("a", "Alpha")
        let found = Milestone.all(in: [month("2025-12", [(a, 400)])])
        XCTAssertEqual(found.first?.title, "1,000 minutes")
        XCTAssertEqual(found.filter { $0.id.hasPrefix("artist-") }.map { $0.count }, [250, 100, 50])
        XCTAssertEqual(found.filter { $0.id.hasPrefix("song-") }.map { $0.count }, [250, 100, 50, 25])
        XCTAssertEqual(Set(found.map { $0.id }).count, found.count)
        XCTAssertEqual(Milestone.grouped(250_000), "250,000")
        XCTAssertEqual(Milestone.grouped(999), "999")
        XCTAssertEqual(Milestone.all(in: []), [])
    }
}
