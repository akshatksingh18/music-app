import XCTest
@testable import MusicCore

final class PlaylistM3UTests: XCTestCase {
    func testExtendedEntriesFileNamesAndLinks() {
        let text = "\u{FEFF}#EXTM3U\r\n#PLAYLIST:Drive\r\n#EXTINF:215,Daft Punk - One More Time\r\n/Music/Daft Punk/01 One More Time.mp3\r\n\r\n"
            + "C:\\Music\\Queen\\07 - Bohemian Rhapsody.flac\n"
            + "#EXTINF:-1,Tame Impala - The Less I Know the Better\nhttps://music.youtube.com/watch?v=2SUwOgmvzK4&list=RD\n"
            + "https://youtu.be/dQw4w9WgXcQ\nhttps://www.youtube.com/watch?v=abcdefghijk&t=30\n"
            + "file:///storage/Some%20Band%20-%20Night%20Song.ogg\n"
        let tracks = PlaylistM3U.tracks(text)
        XCTAssertEqual(tracks.map(\.title), ["One More Time", "Bohemian Rhapsody", "The Less I Know the Better", "dQw4w9WgXcQ", "abcdefghijk", "Night Song"])
        XCTAssertEqual(tracks.map(\.artist), ["Daft Punk", "", "Tame Impala", "", "", "Some Band"])
        XCTAssertEqual(tracks[2].videoId, "2SUwOgmvzK4")
        XCTAssertEqual(tracks[3].videoId, "dQw4w9WgXcQ")
        XCTAssertEqual(tracks[4].videoId, "abcdefghijk")
        XCTAssertNil(tracks[0].videoId)
    }

    func testNothingUsable() {
        XCTAssertTrue(PlaylistM3U.tracks("#EXTM3U\n# just a comment\n\n").isEmpty)
        XCTAssertNil(PlaylistM3U.videoId(in: "https://example.com/watch?v=dQw4w9WgXcQ"))
        XCTAssertEqual(PlaylistM3U.split("03 - Title")?.title, "Title")
        XCTAssertEqual(PlaylistM3U.split("03 - Title")?.artist, "")
    }

    func testAnImportAddsAPlaylistNamedAfterTheFile() {
        var export = SpotifyExport()
        XCTAssertEqual(export.add(m3u: "#EXTINF:1,A - B\nb.mp3\n", name: " Road trip "), 1)
        XCTAssertEqual(export.playlists.last?.name, "Road trip")
        XCTAssertEqual(export.add(m3u: "#EXTM3U\n", name: "Empty"), 0)
        XCTAssertEqual(export.playlists.count, 1)
    }
}
