import Foundation
import MusicCore
import XCTest

/// One damaged entry in the library file drops alone; the rest of the library stays.
final class LossyDecodingTests: XCTestCase {
    private func song(_ id: String) -> MediaItem { MediaItem(kind: .song, title: id, artist: "Amy", videoId: id) }

    func testADamagedEntryDropsAlone() throws {
        var library = LocalLibrary()
        _ = library.like([song("a"), song("b"), song("c")])
        let list = library.createPlaylist(named: "Mix", at: Date(timeIntervalSince1970: 1_000))
        _ = library.add([song("p"), song("q")], toPlaylist: list, at: Date(timeIntervalSince1970: 1_000))
        library.recordPlay(song("a"), at: Date(timeIntervalSince1970: 2_000))
        library.recordPlay(song("b"), at: Date(timeIntervalSince1970: 3_000))
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(library)) as? [String: Any])

        var liked = try XCTUnwrap(object["liked"] as? [Any])
        liked[1] = ["title": 7]
        object["liked"] = liked
        var history = try XCTUnwrap(object["history"] as? [Any])
        history[0] = "not a play"
        object["history"] = history
        var playlists = try XCTUnwrap(object["playlists"] as? [[String: Any]])
        var items = try XCTUnwrap(playlists[0]["items"] as? [Any])
        items.insert(NSNull(), at: 0)
        playlists[0]["items"] = items
        object["playlists"] = playlists
        object["bookmarks"] = "not a list"

        let decoder = JSONDecoder()
        let dropped = DroppedEntries()
        decoder.userInfo[.droppedEntries] = dropped
        let read = try decoder.decode(LocalLibrary.self, from: JSONSerialization.data(withJSONObject: object))
        XCTAssertEqual(dropped.count, 4, "a song, a play, a playlist entry and the bookmarks list")
        XCTAssertEqual(read.liked.compactMap(\.videoId), ["a", "c"])
        XCTAssertEqual(read.history.count, 1)
        XCTAssertEqual(read.playlists.first?.items.compactMap(\.videoId), ["p", "q"])
        XCTAssertTrue(read.bookmarks.isEmpty)
    }
}
