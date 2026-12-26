import Foundation
import XCTest
@testable import MusicCore

/// Synthetic LRC and LRCLIB answers only; no real lyrics.
final class SyncedLyricsTests: XCTestCase {
    func testParsesStampsTagsAndRepeatedLines() throws {
        let lrc = """
        [ar:Someone]
        [offset:+500]
        [00:01.00]First line
        [00:05.50][01:10.25]Chorus line
        [00:03:20]Second line
        not stamped
        [00:08.00]
        """
        let lyrics = try XCTUnwrap(SyncedLyrics(lrc: lrc))
        XCTAssertEqual(lyrics.lines.map(\.text), ["First line", "Second line", "Chorus line", "", "Chorus line"])
        XCTAssertEqual(lyrics.lines.map(\.time), [0.5, 2.7, 5.0, 7.5, 69.75])
        XCTAssertEqual(lyrics.lines.map(\.index), [0, 1, 2, 3, 4])
        XCTAssertNil(SyncedLyrics(lrc: "just text\nmore text"))
    }

    func testChoicesKeepEveryVersionOnceTimedFirst() {
        let plain = LRCLIBRecord(duration: 200, plainLyrics: "a")
        let far = LRCLIBRecord(duration: 260, syncedLyrics: "[00:01.00]b")
        let near = LRCLIBRecord(duration: 201, syncedLyrics: "[00:02.00]b")
        let records = [plain, far, near, far, LRCLIBRecord(duration: 200, instrumental: true)]
        XCTAssertEqual(LRCLIB.choices(records, duration: 200), [near, far, plain])
    }

    func testLineIndexIsTheLastStartedLine() throws {
        let lyrics = try XCTUnwrap(SyncedLyrics(lrc: "[00:02.00]a\n[00:04.00]b\n[00:06.00]c"))
        XCTAssertNil(lyrics.lineIndex(at: 1.9))
        XCTAssertEqual(lyrics.lineIndex(at: 2), 0)
        XCTAssertEqual(lyrics.lineIndex(at: 5.99), 1)
        XCTAssertEqual(lyrics.lineIndex(at: 600), 2)
    }

    func testRequestsCarryOnlyTheSong() throws {
        let get = try XCTUnwrap(LRCLIB.getURL(title: "Night Drive (Official Video)", artist: "Mira Vale & Oren", album: "Lights", duration: 233.6))
        let items = try XCTUnwrap(URLComponents(url: get, resolvingAgainstBaseURL: false)?.queryItems)
        XCTAssertEqual(get.host, "lrclib.net")
        XCTAssertEqual(get.path, "/api/get")
        XCTAssertEqual(items.map(\.name), ["track_name", "artist_name", "album_name", "duration"])
        XCTAssertEqual(items.map(\.value), ["Night Drive", "Mira Vale", "Lights", "234"])
        let search = try XCTUnwrap(LRCLIB.searchURL(title: "Song [Lyrics]", artist: "A feat. B"))
        XCTAssertEqual(search.path, "/api/search")
        XCTAssertEqual(URLComponents(url: search, resolvingAgainstBaseURL: false)?.queryItems?.map(\.value), ["Song", "A"])
    }

    func testTitleCleaning() {
        XCTAssertEqual(LRCLIB.cleanTitle("Song (Official Music Video)"), "Song")
        XCTAssertEqual(LRCLIB.cleanTitle("Song [HD]"), "Song")
        XCTAssertEqual(LRCLIB.cleanTitle("Song - Remastered 2011"), "Song")
        XCTAssertEqual(LRCLIB.cleanTitle("Song (feat. Someone)"), "Song (feat. Someone)", "credits stay")
    }

    func testBestPrefersTimedLyricsAtTheRightLength() throws {
        let records = try JSONDecoder().decode([LRCLIBRecord].self, from: Data("""
        [
          {"trackName":"Song","duration":300,"plainLyrics":"x","syncedLyrics":"[00:01.00]x"},
          {"trackName":"Song","duration":211,"plainLyrics":"x","syncedLyrics":null},
          {"trackName":"Song","duration":212,"plainLyrics":"x","syncedLyrics":"[00:01.00]x","extra":1},
          {"trackName":"Song","duration":210,"instrumental":false,"plainLyrics":"","syncedLyrics":""}
        ]
        """.utf8))
        XCTAssertEqual(LRCLIB.best(records, duration: 210)?.duration, 212, "timed beats closer plain; 300 s is another recording")
        XCTAssertEqual(LRCLIB.best(records, duration: nil)?.duration, 300)
        XCTAssertNil(LRCLIB.best([records[3]], duration: 210), "an empty entry is not lyrics")
    }

    func testTimedLyricsSurviveSavingWithADownload() throws {
        let lyrics = try XCTUnwrap(SyncedLyrics(lrc: "[00:01.00]<00:01.00>One <00:01.50>two\n[00:04.00]Three"))
        let copy = try JSONDecoder().decode(SyncedLyrics.self, from: JSONEncoder().encode(lyrics))
        XCTAssertEqual(copy, lyrics)
        XCTAssertEqual(copy.lines.first?.words.count, 2)
    }
}
