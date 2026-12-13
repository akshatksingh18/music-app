import XCTest
@testable import MusicCore

/// Home's Speed dial: songs gone back to lately, recent plays weighing more.
final class SpeedDialTests: XCTestCase {
    func testRecentFavouritesLeadAndOneOffsStayOut() {
        let now = Date(timeIntervalSince1970: 1_799_604_000)
        func plays(_ id: String, _ count: Int, daysAgo: Double) -> [Play] {
            (0..<count).map {
                Play(item: MediaItem(kind: .song, title: id, videoId: id), at: now.addingTimeInterval(-daysAgo * 86_400 - Double($0) * 600))
            }
        }
        let history = plays("old", 5, daysAgo: 25) + plays("week", 3, daysAgo: 1) + plays("once", 1, daysAgo: 0)
            + plays("gone", 9, daysAgo: 40) + plays("mid", 2, daysAgo: 8)
        let dial = Mixes.speedDial(history: history, now: now).compactMap(\.videoId)
        XCTAssertEqual(dial, ["week", "mid", "old"], "this week's three plays beat five a month ago")
        XCTAssertEqual(Mixes.onRepeat(history: history, now: now).first?.videoId, "old", "On repeat counts plays alone")

        let many = (0..<12).flatMap { plays("s\($0)", 2, daysAgo: Double($0)) }
        XCTAssertEqual(Mixes.speedDial(history: many, now: now).count, 9)
        XCTAssertTrue(Mixes.speedDial(history: [], now: now).isEmpty)
    }
}
