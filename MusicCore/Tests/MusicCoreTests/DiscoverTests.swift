import Foundation
import XCTest
@testable import MusicCore

/// Discover's seeds and exclusions, and taking an artist out of the queue.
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

    func testRemoveQueuedByArtist() {
        var upNext = UpNext()
        _ = upNext.add([song("1", artist: "Amy"), song("2", artist: "Zed"), song("3", artist: "amy & Zed")])
        XCTAssertEqual(upNext.removeQueued(byArtist: "Amy"), 2, "a credit list counts its main artist")
        XCTAssertEqual(upNext.queued.compactMap(\.videoId), ["2"])
    }
}

final class LengthSummaryTests: XCTestCase {
    func testLengthSummary() {
        let songs = [MediaItem(kind: .song, title: "A", videoId: "a", duration: 2_400),
                     MediaItem(kind: .song, title: "B", videoId: "b", duration: 1_500),
                     MediaItem(kind: .song, title: "C", videoId: "c")]
        XCTAssertEqual(songs.lengthSummary, "3 songs · 1 h 5 min")
        XCTAssertEqual(Array(songs.prefix(1)).lengthSummary, "1 song · 40 min")
    }
}

final class QueueUndoTests: XCTestCase {
    private func song(_ id: String, artist: String = "Amy") -> MediaItem {
        MediaItem(kind: .song, title: "Song \(id)", artist: artist, videoId: id)
    }

    func testRestoreAfterClearKeepsSongsQueuedSince() {
        var upNext = UpNext()
        _ = upNext.add([song("1"), song("2")])
        let earlier = upNext.queued
        upNext.clearQueued()
        _ = upNext.add([song("3")])
        upNext.restoreQueued(earlier)
        XCTAssertEqual(upNext.queued.compactMap(\.videoId), ["1", "2", "3"])
    }

    func testRestoreAfterRemovingAnArtistPutsTheOrderBack() {
        var upNext = UpNext()
        _ = upNext.add([song("1"), song("2", artist: "Zed"), song("3")])
        let earlier = upNext.queued
        upNext.removeQueued(byArtist: "Amy")
        upNext.restoreQueued(earlier)
        XCTAssertEqual(upNext.queued.compactMap(\.videoId), ["1", "2", "3"])
    }
}
