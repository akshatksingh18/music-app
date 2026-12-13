import XCTest
@testable import MusicCore

/// Playlist CSV: exported with quoting, read back, read from Exportify's columns, and files
/// with no title column or tricky quoting.
final class PlaylistCSVTests: XCTestCase {
    func testExportReadsBack() {
        let items = [
            MediaItem(kind: .song, title: "Hello, \"World\"", artist: "Amy", videoId: "a"),
            MediaItem(kind: .song, title: "Rain", artist: "Bea", videoId: "b"),
        ]
        let text = PlaylistCSV.csv(items)
        XCTAssertTrue(text.hasPrefix(PlaylistCSV.header + "\n"))
        XCTAssertTrue(text.contains("\"Hello, \"\"World\"\"\",Amy"))
        let tracks = PlaylistCSV.tracks(text)
        XCTAssertEqual(tracks.map(\.title), ["Hello, \"World\"", "Rain"])
        XCTAssertEqual(tracks.map(\.artist), ["Amy", "Bea"])
        XCTAssertEqual(tracks.map(\.videoId), ["a", "b"])
    }

    func testVideoIdPicksTheExactResult() {
        let results = [
            MediaItem(kind: .song, title: "Rain", artist: "Amy", videoId: "first"),
            MediaItem(kind: .song, title: "Rain (Live)", artist: "Amy", videoId: "live"),
        ]
        XCTAssertEqual(SpotifyExport.match(SpotifyTrack(title: "Rain", artist: "Amy", videoId: "live"), in: results)?.videoId, "live")
        XCTAssertEqual(SpotifyExport.match(SpotifyTrack(title: "Rain", artist: "Amy", videoId: "gone"), in: results)?.videoId, "first")
        XCTAssertEqual(SpotifyExport.match(SpotifyTrack(title: "Rain", artist: "Amy"), in: results)?.videoId, "first")
    }

    func testExportifyColumns() {
        let text = "\u{FEFF}\"Track URI\",\"Track Name\",\"Artist URI(s)\",\"Artist Name(s)\",\"Album Name\"\r\n"
            + "\"spotify:track:1\",\"Song One\",\"spotify:artist:1\",\"Amy, Bea\",\"First\"\r\n"
            + "\"spotify:track:2\",\"Line\nBreak\",\"spotify:artist:2\",\"Cy\",\"\"\r\n\r\n"
        let tracks = PlaylistCSV.tracks(text)
        XCTAssertEqual(tracks.count, 2)
        XCTAssertEqual(tracks[0], SpotifyTrack(title: "Song One", artist: "Amy, Bea", album: "First"))
        XCTAssertEqual(tracks[1].title, "Line\nBreak")
    }

    func testNoTitleColumnOrRowsWithoutTitles() {
        XCTAssertTrue(PlaylistCSV.tracks("uri,length\nx,3\n").isEmpty)
        XCTAssertTrue(PlaylistCSV.tracks("").isEmpty)
        XCTAssertEqual(PlaylistCSV.tracks("Title\n\n  \nSong\n").map(\.title), ["Song"])
    }

    func testAddsAPlaylistNamedAfterTheFile() {
        var export = SpotifyExport()
        XCTAssertEqual(export.add(csv: "Song,Artist\nRain,Amy\nSun,Bea\n", name: "Road trip"), 2)
        XCTAssertEqual(export.playlists.map(\.name), ["Road trip"])
        XCTAssertEqual(export.trackCount, 2)
        XCTAssertEqual(export.add(csv: "nothing\n1\n", name: "Empty"), 0)
        XCTAssertEqual(export.playlists.count, 1)
    }
}
