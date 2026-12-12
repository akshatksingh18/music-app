import Foundation
import XCTest
@testable import MusicCore

/// Most played sorting, combining playlists, the busiest weekday and shuffling the queue.
final class SortAndCombineTests: XCTestCase {
    private func song(_ id: String) -> MediaItem {
        MediaItem(kind: .song, title: "Song \(id)", artist: "Test Artist", videoId: id, duration: 180)
    }

    func testMostPlayedFirstKeepsOrderOnTies() {
        var library = LocalLibrary()
        var month = MonthSummary(month: "2026-02")
        month.add([song("b"), song("b"), song("c")].map { Play(item: $0, at: Date(timeIntervalSince1970: 0)) })
        library.months = [month]
        XCTAssertEqual(library.mostPlayedFirst([song("a"), song("c"), song("b"), song("d")]).compactMap(\.videoId),
                       ["b", "c", "a", "d"])
    }

    func testCombinedPlaylistLeavesOutSongsAlreadyIn() throws {
        var library = LocalLibrary()
        let now = Date()
        let first = library.createPlaylist(named: "Gym", items: [song("1"), song("2")], at: now)
        let second = library.createPlaylist(named: "Run", items: [song("2"), song("3")], at: now)
        let combined = try XCTUnwrap(library.combinePlaylists(first, with: second, at: now))
        let playlist = try XCTUnwrap(library.playlists.first { $0.id == combined })
        XCTAssertEqual(playlist.name, "Gym + Run")
        XCTAssertEqual(playlist.items.compactMap(\.videoId), ["1", "2", "3"])
        XCTAssertEqual(library.playlists.count, 3, "both originals stay")
        XCTAssertNil(library.combinePlaylists(first, with: first, at: now))
    }

    func testBusiestWeekdayNeedsTwoWeeks() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let now = Date(timeIntervalSince1970: 1_781_000_000)
        let plays = (0..<20).map { offset in
            Play(item: song("s\(offset)"), at: now.addingTimeInterval(-Double(offset % 3 == 0 ? 0 : offset) * 86_400 - 60))
        }
        let month = ListeningStats(history: plays, days: 30, now: now, calendar: calendar)
        XCTAssertEqual(month.busiestWeekday, calendar.component(.weekday, from: now.addingTimeInterval(-60)))
        XCTAssertEqual(month.weekdays.reduce(0, +), 20)
        XCTAssertNil(ListeningStats(history: plays, days: 7, now: now, calendar: calendar).busiestWeekday)
    }

    func testTopSongsKeepFifty() {
        let now = Date()
        let plays = (0..<60).map { Play(item: song("t\($0)"), at: now.addingTimeInterval(-Double($0) * 60)) }
        XCTAssertEqual(ListeningStats(history: plays, days: 7, now: now).topSongs.count, 50)
    }

    func testFindAndSortSongs() {
        let songs = [MediaItem(kind: .song, title: "beta", artist: "Zed", album: "One", videoId: "1"),
                     MediaItem(kind: .song, title: "Alpha", artist: "zed", album: "Two", videoId: "2"),
                     MediaItem(kind: .song, title: "Gamma", artist: "Amy", album: "One", videoId: "3")]
        XCTAssertEqual(songs.matching(" one ").compactMap(\.videoId), ["1", "3"], "album matched, spaces ignored")
        XCTAssertEqual(songs.matching("").count, 3)
        XCTAssertEqual(songs.sortedByTitle().compactMap(\.videoId), ["2", "1", "3"])
        XCTAssertEqual(songs.sortedByArtist().compactMap(\.videoId), ["3", "2", "1"], "same artist: by title")
        XCTAssertEqual(songs.sortedBy(\.album).compactMap(\.videoId), ["1", "3", "2"])
    }

        func testShufflingTheQueueKeepsItsSongs() {
        var upNext = UpNext()
        _ = upNext.add((1...6).map { song("q\($0)") })
        var generator = SystemRandomNumberGenerator()
        upNext.shuffleQueued(using: &generator)
        XCTAssertEqual(Set(upNext.queued.compactMap(\.videoId)), Set((1...6).map { "q\($0)" }))
    }
}
