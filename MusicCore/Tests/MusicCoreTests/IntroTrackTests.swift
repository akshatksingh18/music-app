import Foundation
import XCTest
@testable import MusicCore

/// A month's and a year's first song (Spotify Wrapped's Intro Track), the top artist's share of
/// a month or year, and where a phone playlist adds new songs.
final class IntroTrackTests: XCTestCase {
    private let utc: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()

    private func song(_ id: String, _ artist: String = "Amy") -> MediaItem {
        MediaItem(kind: .song, title: id, artist: artist, videoId: id, duration: 180)
    }

    /// 2027-01-01 00:00 UTC plus `days`.
    private func day(_ days: Double) -> Date { Date(timeIntervalSince1970: 1_798_761_600 + days * 86_400) }

    func testAMonthKeepsItsEarliestPlay() {
        var month = MonthSummary(month: "2027-01")
        month.add([Play(item: song("b"), at: day(5)), Play(item: song("a"), at: day(2))])
        XCTAssertEqual(month.first?.item.videoId, "a")
        month.add([Play(item: song("c"), at: day(9))])
        XCTAssertEqual(month.first?.item.videoId, "a")
        month.add([Play(item: song("d"), at: day(0))])
        XCTAssertEqual(month.first?.item.videoId, "d")
    }

    func testAMonthKeptBeforeFirstPlaysStaysUnknown() throws {
        // A month saved by an earlier build: plays, no first.
        var month = MonthSummary(month: "2027-01")
        month.plays = 4
        month.add([Play(item: song("a"), at: day(20))])
        XCTAssertNil(month.first, "its earlier plays are not known")
        let json = #"{"month":"2027-01","plays":3,"seconds":540,"songs":[],"artists":[]}"#
        XCTAssertNil(try JSONDecoder().decode(MonthSummary.self, from: Data(json.utf8)).first)
    }

    func testMergingASpotifyMonthWithoutAFirst() {
        var spotify = MonthSummary(month: "2027-01")
        spotify.plays = 5
        var fresh = MonthSummary(month: "2027-01")
        fresh.merge(spotify)
        XCTAssertNil(fresh.first)
        var mine = MonthSummary(month: "2027-01")
        mine.add([Play(item: song("a"), at: day(3))])
        mine.merge(MonthSummary(month: "2027-01"))
        XCTAssertEqual(mine.first?.item.videoId, "a", "an empty month changes nothing")
        mine.merge(spotify)
        XCTAssertNil(mine.first)
    }

    func testListeningMonthsJoinArchivedAndHistoryFirsts() {
        var library = LocalLibrary()
        var archived = MonthSummary(month: "2027-01")
        archived.add([Play(item: song("a"), at: day(1))])
        library.months = [archived]
        library.history = [Play(item: song("b"), at: day(40)), Play(item: song("c"), at: day(10))]
        let months = library.listeningMonths(calendar: utc)
        XCTAssertEqual(months.map(\.month), ["2027-02", "2027-01"])
        XCTAssertEqual(months[1].first?.item.videoId, "a")
        XCTAssertEqual(months[0].first?.item.videoId, "b")
    }

    func testAYearTakesItsEarliestMonthsFirst() {
        var january = MonthSummary(month: "2027-01")
        january.add([Play(item: song("a"), at: day(4))])
        var march = MonthSummary(month: "2027-03")
        march.add([Play(item: song("c"), at: day(60))])
        XCTAssertEqual(YearSummary(year: 2027, months: [march, january]).first?.item.videoId, "a")
        var imported = MonthSummary(month: "2027-01")
        imported.plays = 8
        XCTAssertNil(YearSummary(year: 2027, months: [march, imported]).first, "January's first is not known")
    }

    func testTopArtistShareFromTenPlays() {
        var month = MonthSummary(month: "2027-01")
        month.add((0..<3).map { Play(item: song("a\($0)", "Amy"), at: day(Double($0))) }
            + (0..<6).map { Play(item: song("b\($0)", "Bo"), at: day(Double($0))) })
        XCTAssertNil(month.topArtistShare, "9 plays")
        month.add([Play(item: song("b9", "Bo"), at: day(9))])
        XCTAssertEqual(month.topArtistShare, 70)
        XCTAssertEqual(YearSummary(year: 2027, months: [month]).topArtistShare, 70)
    }

    func testPlaylistAddsAtTheEndOrTop() {
        var library = LocalLibrary()
        let playlist = LocalPlaylist(name: "Road", items: [song("a")], updated: day(0))
        library.playlists = [playlist]
        XCTAssertEqual(library.add([song("b"), song("a"), song("c"), song("b")], toPlaylist: playlist.id, at: day(1)), 2)
        XCTAssertEqual(library.playlists[0].items.compactMap(\.videoId), ["a", "b", "c"])
        library.setAddsToTop(true, ofPlaylist: playlist.id)
        library.add([song("d"), song("e")], toPlaylist: playlist.id, at: day(2))
        library.add(song("f"), toPlaylist: playlist.id, at: day(3))
        XCTAssertEqual(library.playlists[0].items.compactMap(\.videoId), ["f", "d", "e", "a", "b", "c"])
        XCTAssertEqual(library.playlists[0].updated, day(3))
        XCTAssertEqual(library.add([song("a")], toPlaylist: playlist.id, at: day(4)), 0)
        XCTAssertEqual(library.playlists[0].updated, day(3), "nothing added, nothing changed")
    }

    func testOlderPlaylistsAddAtTheEnd() throws {
        let json = #"{"id":"6F9619FF-8B86-D011-B42D-00C04FC964FF","name":"Old","items":[]}"#
        XCTAssertFalse(try JSONDecoder().decode(LocalPlaylist.self, from: Data(json.utf8)).addsToTop)
    }
}
