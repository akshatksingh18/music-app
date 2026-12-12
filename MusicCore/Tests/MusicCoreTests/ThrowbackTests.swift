import Foundation
import XCTest
@testable import MusicCore

/// Snooze, top albums, the "A year ago" month and Liked songs' artist chips.
final class ThrowbackTests: XCTestCase {
    // Now: isBlocked checks snoozes against the clock.
    private let now = Date()

    private func song(_ id: String, artist: String = "Test Artist", album: String = "", albumId: String? = nil) -> MediaItem {
        MediaItem(kind: .song, title: "Song \(id)", artist: artist, album: album, videoId: id, duration: 180, albumId: albumId)
    }

    func testSnoozedSongsAreSkippedUntilTheirDate() throws {
        var library = LocalLibrary()
        let tired = song("v1")
        let until = try XCTUnwrap(library.snooze(tired, now: now))
        XCTAssertEqual(until.timeIntervalSince(now), 30 * 86_400, accuracy: 7_200)
        XCTAssertTrue(library.isSnoozed("v1", now: now))
        XCTAssertTrue(library.isBlocked(tired), "skipped like a hidden song")
        XCTAssertEqual(library.playable([tired, song("v2")]).compactMap(\.videoId), ["v2"])
        XCTAssertFalse(library.isSnoozed("v1", now: until.addingTimeInterval(1)), "back once the date passes")

        library.snooze(tired, now: now, days: 1)
        XCTAssertEqual(library.snoozed.count, 1, "snoozing again replaces")
        library.dropEndedSnoozes(now: now.addingTimeInterval(2 * 86_400))
        XCTAssertTrue(library.snoozed.isEmpty)

        library.snooze(tired, now: Date())
        library.unsnooze("v1")
        XCTAssertFalse(library.isBlocked(tired))
    }

    func testTopAlbumsCountPlaysByAlbum() {
        let plays = [song("a1", album: "First", albumId: "MPREb_1"), song("b1", artist: "Other", album: "Second"),
                     song("a2", album: "First", albumId: "MPREb_1"), song("b2", artist: "Other", album: "Second"),
                     song("b3", artist: "Other", album: "Second"), song("c1")]
            .enumerated().map { Play(item: $0.element, at: now.addingTimeInterval(Double($0.offset - 10) * 60)) }
        let stats = ListeningStats(history: plays, days: 7, now: now)
        XCTAssertEqual(stats.topAlbums.map(\.title), ["Second", "First"], "songs with no album are left out")
        XCTAssertEqual(stats.topAlbums.map(\.plays), [3, 2])
        XCTAssertEqual(stats.topAlbums.last?.sample.albumId, "MPREb_1")
        XCTAssertEqual(stats.topAlbums.first?.artist, "Other")
    }

    func testAYearAgoIsThisMonthLastYear() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        var library = LocalLibrary()
        XCTAssertTrue(library.yearsAgo(now: now, maxYears: 1, calendar: calendar).isEmpty)
        let then = calendar.date(byAdding: .year, value: -1, to: now)!
        var month = MonthSummary(month: MonthSummary.key(of: then, calendar: calendar))
        month.add([Play(item: song("old"), at: then)])
        library.spotifyMonths = [month]
        var other = MonthSummary(month: MonthSummary.key(of: calendar.date(byAdding: .month, value: -13, to: now)!, calendar: calendar))
        other.add([Play(item: song("older"), at: then)])
        library.months = [other]
        XCTAssertEqual(library.yearsAgo(now: now, maxYears: 1, calendar: calendar).first?.month.songs.map(\.item.videoId), ["old"])
    }

    func testLikedArtistChipsNeedThreeSongs() {
        var library = LocalLibrary()
        library.liked = [song("1", artist: "Band A"), song("2", artist: "Band B"), song("3", artist: "band a"),
                         song("4", artist: "Band B"), song("5", artist: "Band A"), song("6", artist: "Band B"),
                         song("7", artist: "Band B"), song("8", artist: "Solo")]
        XCTAssertEqual(library.likedArtists(), ["Band B", "Band A"], "most first, at least three each")
        XCTAssertEqual(library.likedSongs(byArtist: "Band A", id: nil).compactMap(\.videoId), ["1", "3", "5"], "names matched loosely")
    }
}
