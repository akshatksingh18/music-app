import Foundation
import XCTest
@testable import MusicCore

/// Discover's seeds, week key and the songs it leaves out.
final class DiscoverTests: XCTestCase {
    private func song(_ id: String, artist: String = "Test Artist") -> MediaItem {
        MediaItem(kind: .song, title: "Song \(id)", artist: artist, videoId: id, duration: 180)
    }

    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }

    func testSeedsMoveOnEachWeek() {
        let now = Date(timeIntervalSince1970: 1_781_000_000)
        // Song n played n + 1 times, so the top ten are s9 down to s0.
        let history = (0..<10).flatMap { n in
            (0...n).map { k in Play(item: song("s\(n)"), at: now.addingTimeInterval(-Double(n * 20 + k + 1) * 3_600)) }
        }
        let thisWeek = Mixes.discoverSeeds(history: history, now: now, calendar: calendar)
        let nextWeek = Mixes.discoverSeeds(history: history, now: now.addingTimeInterval(7 * 86_400), calendar: calendar)
        XCTAssertEqual(thisWeek.count, 3)
        XCTAssertEqual(Set(thisWeek.compactMap(\.videoId)).count, 3)
        XCTAssertNotEqual(thisWeek.compactMap(\.videoId), nextWeek.compactMap(\.videoId))
        XCTAssertTrue(Mixes.discoverSeeds(history: Array(history.prefix(3)), now: now, calendar: calendar).isEmpty,
                      "fewer than three songs: no Discover")

        let newPicks = Mixes.discoverSeeds(history: history, now: now, round: 1, calendar: calendar)
        XCTAssertEqual(newPicks.count, 3)
        XCTAssertTrue(Set(newPicks.compactMap { $0.videoId }).isDisjoint(with: thisWeek.compactMap { $0.videoId }),
                      "New picks grow from three other top songs")
        XCTAssertEqual(newPicks.compactMap { $0.videoId }, nextWeek.compactMap { $0.videoId },
                       "one round on is next week's seeds")
    }

    func testALeadingSongComesFirst() {
        let calendar = Calendar(identifier: .gregorian)
        let now = Date(timeIntervalSince1970: 1_796_000_000)
        let history = (0..<5).flatMap { n in
            (0...n).map { k in Play(item: song("s\(n)"), at: now.addingTimeInterval(-Double(n * 20 + k + 1) * 3_600)) }
        }
        let seeds = Mixes.discoverSeeds(history: history, now: now, leading: song("new"), calendar: calendar)
        XCTAssertEqual(seeds.count, 3)
        XCTAssertEqual(seeds.first?.videoId, "new")
        let topOne = Mixes.discoverSeeds(history: history, now: now, leading: song("s4"), calendar: calendar)
        XCTAssertEqual(topOne.first?.videoId, "s4")
        XCTAssertEqual(Set(topOne.compactMap { $0.videoId }).count, 3, "a top song leads without repeating")
        let little = Array(history.prefix(1))
        XCTAssertEqual(Mixes.discoverSeeds(history: little, now: now, leading: song("new"), calendar: calendar).count, 2,
                       "one played song is enough with a leading song")
        XCTAssertTrue(Mixes.discoverSeeds(history: [], now: now, leading: song("new"), calendar: calendar).isEmpty)
    }

    func testBasisNamesTheSeeds() {
        XCTAssertEqual(Mixes.discoverBasis([song("a"), song("b"), song("c")]), "Based on Song a, Song b and Song c")
        XCTAssertEqual(Mixes.discoverBasis([song("a")]), "Based on Song a")
        XCTAssertNil(Mixes.discoverBasis([]))
    }

    func testWeekKey() {
        // 31 December 2026 falls in the Sunday-to-Saturday week holding 1 January 2027.
        XCTAssertEqual(Mixes.discoverWeek(now: Date(timeIntervalSince1970: 1_798_675_200), calendar: calendar), "2027-W01")
        XCTAssertEqual(Mixes.discoverWeek(now: Date(timeIntervalSince1970: 1_781_000_000), calendar: calendar).count, 8)
    }

    func testKnownSongsCoverHistoryLikesAndMonths() {
        var library = LocalLibrary()
        library.history = [Play(item: song("h"), at: Date())]
        library.liked = [song("l")]
        var month = MonthSummary(month: "2025-01")
        month.add([Play(item: song("m"), at: Date(timeIntervalSince1970: 0))])
        library.months = [month]
        XCTAssertEqual(library.knownSongIds, ["h", "l", "m"])
    }
}
