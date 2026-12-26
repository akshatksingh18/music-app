import XCTest
@testable import MusicCore

final class AlbumRecordingsTests: XCTestCase {
    private func track(_ title: String, _ id: String?, _ kind: ItemKind = .video, _ duration: Double = 200) -> MediaItem {
        MediaItem(kind: kind, title: title, videoId: id, duration: duration)
    }

    func testMusicVideosBecomeTheAlbumsRecordings() {
        var page = CollectionPage(kind: .album, title: "Album", playlistId: "OLAK5uy_x", tracks: [
            track("One", "video1"), track("Two", "song2", .song), track("Three", "video3"), track("Gone", nil),
        ])
        XCTAssertTrue(page.hasVideoTracks)
        // The list leaves out a song, so the third is found by its name.
        page.takeRecordings(from: [track("one ", "song1", .song, 190), track("Three", "song3", .song)])
        XCTAssertEqual(page.tracks.map(\.videoId), ["song1", "song2", "song3", nil])
        XCTAssertEqual(page.tracks[0].duration, 190)
        XCTAssertEqual(page.tracks[0].kind, .song)
        XCTAssertTrue(page.playsOwnTracks)
        XCTAssertFalse(page.hasVideoTracks)
    }

    func testDownloadedOnesAndOtherNamesStay() {
        let tracks = [track("One", "video1"), track("Two", "video2"), track("Three", "video3")]
        var page = CollectionPage(kind: .album, title: "Album", tracks: tracks)
        page.takeRecordings(from: [track("One", "song1", .song), track("Else", "song2", .song), track("Three", "clip3")], keeping: ["video1"])
        XCTAssertEqual(page.tracks, tracks)
        XCTAssertFalse(page.playsOwnTracks)
    }

    func testTwoSongsOfOneNameKeepTheirPlaces() {
        var page = CollectionPage(kind: .album, title: "Album", tracks: [track("Intro", "video1"), track("Intro", "video2")])
        page.takeRecordings(from: [track("Intro", "song1", .song), track("Intro", "song2", .song)])
        XCTAssertEqual(page.tracks.map(\.videoId), ["song1", "song2"])
    }
}
