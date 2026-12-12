import Foundation
import XCTest
@testable import MusicCore

/// Artists new to Akshat, the top artist's share and place, and the years-ago months.
final class NewArtistsTests: XCTestCase {
    /// 2027-01-01 00:00 UTC.
    private let now = Date(timeIntervalSince1970: 1_798_761_600)

    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }

    private func song(_ id: String, _ artist: String) -> MediaItem {
        MediaItem(kind: .song, title: "Song \(id)", artist: artist, videoId: id, duration: 180)
    }

    func testNewArtistsLeaveOutOnesHeardBefore() {
        var library = LocalLibrary()
        library.history = [
            Play(item: song("1", "Nova"), at: now.addingTimeInterval(-3_600)),
            Play(item: song("2", "Nova & Amy"), at: now.addingTimeInterval(-7_200)),
            Play(item: song("3", "Amy"), at: now.addingTimeInterval(-2 * 86_400)),
            Play(item: song("4", "Old"), at: now.addingTimeInterval(-86_400)),
            Play(item: song("5", "Amy"), at: now.addingTimeInterval(-20 * 86_400)),
        ]
        var month = MonthSummary(month: "2026-01")
        month.artists = [MonthSummary.Artist(name: "Old", plays: 4)]
        library.months = [month]
        let new = library.newArtists(days: 7, now: now, calendar: calendar)
        XCTAssertEqual(new.map(\.name), ["Nova"], "a credit list counts its main artist")
        XCTAssertEqual(new.first?.plays, 2)
    }

    func testNothingEarlierMeansNoNewArtists() {
        var library = LocalLibrary()
        library.history = [Play(item: song("1", "Nova"), at: now.addingTimeInterval(-3_600))]
        XCTAssertTrue(library.newArtists(days: 7, now: now, calendar: calendar).isEmpty)
    }

    func testYearsAgoFindsEachYearWithSongs() {
        var library = LocalLibrary()
        var lastYear = MonthSummary(month: "2026-01")
        lastYear.songs = [MonthSummary.Song(item: song("a", "Amy"), plays: 3)]
        var threeYears = MonthSummary(month: "2024-01")
        threeYears.songs = [MonthSummary.Song(item: song("b", "Zed"), plays: 2)]
        library.spotifyMonths = [lastYear, threeYears, MonthSummary(month: "2025-01")]
        let found = library.yearsAgo(now: now, calendar: calendar)
        XCTAssertEqual(found.map(\.years), [1, 3])
        XCTAssertEqual(found.map(\.title), ["A year ago", "3 years ago"])
    }

    func testTopArtistShareAndRank() {
        let history = (0..<10).map { index in
            Play(item: song("\(index)", index < 6 ? "Zed" : "Amy & Zed"), at: now.addingTimeInterval(-Double(index + 1) * 60))
        }
        let stats = ListeningStats(history: history, days: 7, now: now, calendar: calendar)
        XCTAssertEqual(stats.topArtistShare, 60)
        XCTAssertEqual(stats.rank(ofArtist: "zed"), 1)
        XCTAssertEqual(stats.rank(ofArtist: "Amy"), 2)
        XCTAssertNil(stats.rank(ofArtist: "Nobody"))
        XCTAssertNil(ListeningStats(history: Array(history.prefix(9)), days: 7, now: now, calendar: calendar).topArtistShare)
    }
}
