import XCTest
@testable import MusicCore

final class PickOfTheDayTests: XCTestCase {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()

    private func song(_ id: String) -> MediaItem {
        MediaItem(kind: .song, title: "Song \(id)", subtitle: "", videoId: id)
    }

    func testOnePickADayThatPlaysTodayDoNotChange() {
        let liked = (0..<20).map { song("s\($0)") }
        let morning = Date(timeIntervalSince1970: 1_796_000_000)
        let start = calendar.startOfDay(for: morning)
        let pick = Mixes.pickOfTheDay(liked: liked, history: [], now: start.addingTimeInterval(3_600), calendar: calendar)
        XCTAssertNotNil(pick)
        let played = [Play(item: pick!, at: start.addingTimeInterval(7_200))]
        XCTAssertEqual(Mixes.pickOfTheDay(liked: liked, history: played, now: start.addingTimeInterval(80_000), calendar: calendar)?.videoId,
                       pick?.videoId, "the same all day, even once played")
        let week = (0..<10).compactMap {
            Mixes.pickOfTheDay(liked: liked, history: [], now: start.addingTimeInterval(Double($0) * 86_400 + 3_600), calendar: calendar)?.videoId
        }
        XCTAssertGreaterThan(Set(week).count, 3, "changes from day to day")
        XCTAssertEqual(Mixes.pickOfTheDay(liked: Array(liked.reversed()), history: [], now: start.addingTimeInterval(3_600), calendar: calendar)?.videoId,
                       pick?.videoId, "the order of liked songs does not matter")
    }

    func testPrefersSongsNotPlayedLately() {
        let liked = (0..<6).map { song("s\($0)") }
        let now = Date(timeIntervalSince1970: 1_796_000_000)
        let yesterday = calendar.startOfDay(for: now).addingTimeInterval(-3_600)
        let history = (0..<4).map { Play(item: song("s\($0)"), at: yesterday) }
        for day in 0..<10 {
            let pick = Mixes.pickOfTheDay(liked: liked, history: history, now: now.addingTimeInterval(Double(day) * 86_400), calendar: calendar)
            XCTAssertTrue(["s4", "s5"].contains(pick?.videoId ?? ""))
        }
        XCTAssertNil(Mixes.pickOfTheDay(liked: Array(liked.prefix(4)), history: [], now: now, calendar: calendar))
    }
}
