import XCTest
@testable import MusicCore

final class MusicLinkTests: XCTestCase {
    func testLinksNameTheirSongListOrArtist() {
        let song = MusicLink.song(videoId: "abcdefghijk")
        XCTAssertEqual(MusicLink("https://music.youtube.com/watch?v=abcdefghijk&list=PLx"), song)
        XCTAssertEqual(MusicLink(" youtu.be/abcdefghijk?si=1 "), song)
        XCTAssertEqual(MusicLink("www.youtube.com/watch?v=abcdefghijk"), song)
        XCTAssertEqual(list("https://music.youtube.com/playlist?list=PLabc-1")?.browseId, "VLPLabc-1")
        XCTAssertEqual(list("https://music.youtube.com/browse/MPREb_abc")?.kind, .album)
        XCTAssertEqual(list("https://music.youtube.com/channel/UCabc")?.kind, .artist)
    }

    func testOtherTextIsSearchedFor() {
        for text in ["", "glass harbour", "youtube", "youtube.com", "https://example.com/watch?v=abcdefghijk", "https://music.youtube.com/explore",
                     "https://music.youtube.com/watch?v=short", "see youtu.be/abcdefghijk"] {
            XCTAssertNil(MusicLink(text), text)
        }
    }

    private func list(_ text: String) -> MediaItem? {
        guard case .list(let item) = MusicLink(text) else { return nil }
        return item
    }
}
