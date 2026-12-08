import XCTest
@testable import MusicCore

final class OfflineLibraryTests: XCTestCase {
    private let start = Date(timeIntervalSince1970: 1_800_000_000)

    private func song(_ id: String, mb: Int, playedDaysAgo: Double = 0) -> SavedSong {
        var song = SavedSong(videoId: id, title: "Song \(id)", artist: "Artist", duration: 200,
                             bytes: mb * 1_000_000, fileName: "\(id).caf", savedAt: start)
        song.lastPlayedAt = start.addingTimeInterval(-playedDaysAgo * 86_400)
        return song
    }

    func testAddReplacesAndKeepsNewestFirst() {
        var library = OfflineLibrary()
        library.add(song("a", mb: 4))
        library.add(song("b", mb: 5))
        XCTAssertEqual(library.songs.map(\.videoId), ["b", "a"])
        library.played("a", at: start.addingTimeInterval(100))
        let replaced = library.add(song("a", mb: 6))
        XCTAssertEqual(replaced?.bytes, 4_000_000)
        XCTAssertEqual(library.songs.map(\.videoId), ["a", "b"])
        XCTAssertEqual(library.song("a")?.lastPlayedAt, start.addingTimeInterval(100), "a newer copy keeps when it was last played")
        XCTAssertEqual(library.totalBytes, 11_000_000)
        XCTAssertTrue(library.contains("b"))
        XCTAssertFalse(library.contains(nil))
    }

    func testOverLimitDropsUnlikedOldestFirstThenLiked() {
        let library = OfflineLibrary(songs: [
            song("new", mb: 4, playedDaysAgo: 0),
            song("liked-old", mb: 4, playedDaysAgo: 30),
            song("old", mb: 4, playedDaysAgo: 20),
            song("mid", mb: 4, playedDaysAgo: 10),
        ])
        XCTAssertEqual(library.overLimit(16_000_000, liked: []), [])
        XCTAssertEqual(library.overLimit(9_000_000, liked: ["liked-old"]).map(\.videoId), ["old", "mid"])
        XCTAssertEqual(library.overLimit(3_000_000, liked: ["liked-old"], keeping: "new").map(\.videoId),
                       ["old", "mid", "liked-old"], "the song playing stays even when still over")
    }

    func testItemUsesTheLocalArtwork() {
        let saved = song("a", mb: 1)
        let local = URL(fileURLWithPath: "/tmp/a.jpg")
        XCTAssertEqual(saved.item(thumbnail: local).thumbnail, local)
        XCTAssertEqual(saved.item(thumbnail: nil).videoId, "a")
        XCTAssertEqual(saved.item(thumbnail: nil).duration, 200)
    }

    func testRemoveAll() {
        var library = OfflineLibrary(songs: [song("a", mb: 1), song("b", mb: 1)])
        XCTAssertEqual(library.removeAll().count, 2)
        XCTAssertTrue(library.songs.isEmpty)
        XCTAssertNil(library.remove("a"))
    }
}
