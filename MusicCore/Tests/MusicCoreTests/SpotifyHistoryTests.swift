import Foundation
import XCTest
@testable import MusicCore

/// Spotify listening history: read, folded into months, matched and kept apart.
final class SpotifyHistoryTests: XCTestCase {
    private let utc: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()

    private let basic = Data("""
    [
      {"endTime": "2024-03-01 13:45", "artistName": "Alpha", "trackName": "First", "msPlayed": 200000},
      {"endTime": "2024-03-02 08:00", "artistName": "Alpha", "trackName": "First", "msPlayed": 100000},
      {"endTime": "2024-03-02 09:00", "artistName": "Beta", "trackName": "Skipped", "msPlayed": 12000},
      {"endTime": "2024-04-10 22:10", "artistName": "Beta feat. Alpha", "trackName": "Second", "msPlayed": 60000}
    ]
    """.utf8)

    private let extended = Data("""
    [
      {"ts": "2023-12-31T23:30:00Z", "ms_played": 180000, "master_metadata_track_name": "Old",
       "master_metadata_album_artist_name": "Gamma", "master_metadata_album_album_name": "Record"},
      {"ts": "2023-12-15T10:00:00Z", "ms_played": 900000, "master_metadata_track_name": null,
       "master_metadata_album_artist_name": null, "episode_name": "A podcast"}
    ]
    """.utf8)

    func testBothHistoryFormatsAreReadAndShortPlaysAndPodcastsLeftOut() throws {
        var export = SpotifyExport()
        try export.add(json: basic)
        try export.add(json: extended)
        XCTAssertEqual(export.listens.count, 4)
        XCTAssertFalse(export.isEmpty)
        XCTAssertEqual(export.trackCount, 0, "history is not songs to import")
        let old = try XCTUnwrap(export.listens.first { $0.track.title == "Old" })
        XCTAssertEqual(old.track.album, "Record")
        XCTAssertEqual(old.seconds, 180)
        XCTAssertEqual(old.at, Date(timeIntervalSince1970: 1_704_065_400))
    }

    func testListensBecomeMonths() throws {
        var export = SpotifyExport()
        try export.add(json: basic)
        try export.add(json: extended)
        let months = SpotifyHistory.months(export.listens, calendar: utc)
        XCTAssertEqual(months.map(\.month), ["2024-04", "2024-03", "2023-12"])
        let march = try XCTUnwrap(months.first { $0.month == "2024-03" })
        XCTAssertEqual(march.plays, 2)
        XCTAssertEqual(march.minutes, 5)
        XCTAssertEqual(march.songs.first?.item.title, "First")
        XCTAssertEqual(march.songs.first?.plays, 2)
        XCTAssertNil(march.songs.first?.item.videoId)
        XCTAssertEqual(months.first?.artists.first?.name, "Beta", "the main artist of a feat. credit")
    }

    func testTopSongsAreMatchedOnceAndSwappedIn() throws {
        var export = SpotifyExport()
        try export.add(json: basic)
        let months = SpotifyHistory.months(export.listens, calendar: utc)
        let wanted = SpotifyHistory.tracksToMatch(months)
        XCTAssertEqual(Set(wanted.map(\.title)), ["First", "Second"])
        let found = MediaItem(kind: .song, title: "First", artist: "Alpha", videoId: "first01")
        let matched = SpotifyHistory.applying([SpotifyTrack(title: "First", artist: "Alpha"): found], to: months)
        let march = try XCTUnwrap(matched.first { $0.month == "2024-03" })
        XCTAssertEqual(march.songs.first?.item.videoId, "first01")
        XCTAssertEqual(march.songs.first?.plays, 2)
        XCTAssertEqual(SpotifyHistory.tracksToMatch(matched).map(\.title), ["Second"])
    }

    func testImportsReplaceTheirMonthsAndAddToTheAppsOwn() throws {
        var export = SpotifyExport()
        try export.add(json: basic)
        let months = SpotifyHistory.months(export.listens, calendar: utc)
        var library = LocalLibrary()
        var own = MonthSummary(month: "2024-03")
        own.add([Play(item: MediaItem(kind: .song, title: "Here", artist: "Delta", videoId: "here01", duration: 120), at: Date())])
        library.months = [own]
        library.importSpotifyMonths(months)
        library.importSpotifyMonths(months)
        XCTAssertEqual(library.spotifyMonths.count, 2, "a second import replaces")
        let march = try XCTUnwrap(library.listeningMonths(calendar: utc).first { $0.month == "2024-03" })
        XCTAssertEqual(march.plays, 3)
        XCTAssertEqual(march.minutes, 7)
        XCTAssertEqual(YearSummary(year: 2024, months: library.listeningMonths(calendar: utc)).plays, 4)

        let data = try JSONEncoder().encode(library)
        XCTAssertEqual(try JSONDecoder().decode(LocalLibrary.self, from: data).spotifyMonths, library.spotifyMonths)
        library.clearHistory()
        XCTAssertTrue(library.spotifyMonths.isEmpty)
    }
}
