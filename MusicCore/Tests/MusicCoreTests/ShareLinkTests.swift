import Foundation
import XCTest
@testable import MusicCore

/// Share links for songs, lists and artists, and a song's link from a moment.
final class ShareLinkTests: XCTestCase {
    func testLinks() {
        let song = MediaItem(kind: .song, title: "Song", videoId: "abc")
        XCTAssertEqual(song.shareLink?.absoluteString, "https://music.youtube.com/watch?v=abc")
        XCTAssertEqual(song.shareLink(at: 83.7)?.absoluteString, "https://music.youtube.com/watch?v=abc&t=83")
        XCTAssertEqual(song.shareLink(at: 0.4)?.absoluteString, "https://music.youtube.com/watch?v=abc")
        let list = MediaItem(kind: .playlist, title: "List", playlistId: "PL1")
        XCTAssertEqual(list.shareLink?.absoluteString, "https://music.youtube.com/playlist?list=PL1")
        XCTAssertEqual(list.shareLink(at: 30), list.shareLink, "only songs start at a moment")
        XCTAssertNil(MediaItem(kind: .playlist, title: "Radio", playlistId: "RDabc").shareLink)
        XCTAssertEqual(MediaItem(kind: .artist, title: "Amy", browseId: "UC1").shareLink?.absoluteString,
                       "https://music.youtube.com/browse/UC1")
    }
}
