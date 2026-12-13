import Foundation
import MusicCore
import XCTest

/// The app's up-next, the download queue and waiting scrobbles drop a damaged entry alone.
final class StoredListsTests: XCTestCase {
    private func song(_ id: String) -> MediaItem { MediaItem(kind: .song, title: id, artist: "Amy", videoId: id) }

    private func damaged(_ data: Data, _ change: (inout [String: Any]) -> Void) throws -> Data {
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        change(&object)
        return try JSONSerialization.data(withJSONObject: object)
    }

    func testUpNextKeepsWhatReads() throws {
        var upNext = UpNext()
        _ = upNext.add([song("a"), song("b"), song("c")])
        upNext.startContext([song("x"), song("y")], name: "Mix")
        let data = try damaged(JSONEncoder().encode(upNext)) { object in
            var queued = object["queued"] as? [Any] ?? []
            queued[1] = ["kind": 42]
            object["queued"] = queued
            object["previous"] = "not a list"
        }
        let read = try JSONDecoder().decode(UpNext.self, from: data)
        XCTAssertEqual(read.queued.map(\.videoId), ["a", "c"])
        XCTAssertEqual(read.context.map(\.videoId), upNext.context.map(\.videoId))
        XCTAssertTrue(read.isPhoneList)
        XCTAssertEqual(try JSONDecoder().decode(UpNext.self, from: JSONEncoder().encode(upNext)), upNext)
        XCTAssertEqual(try JSONDecoder().decode(UpNext.self, from: Data("{}".utf8)), UpNext())
    }

    func testTheDownloadQueueKeepsWhatReads() throws {
        var list = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode([song("a"), song("b")])) as? [Any])
        list.insert(NSNull(), at: 1)
        list.append("junk")
        let data = try JSONSerialization.data(withJSONObject: list)
        XCTAssertEqual(try JSONDecoder().decode(LossyList<MediaItem>.self, from: data).items.map(\.videoId), ["a", "b"])
        XCTAssertEqual(try JSONDecoder().decode(LossyList<MediaItem>.self, from: Data("{}".utf8)).items, [])
    }

    func testWaitingScrobblesKeepWhatReads() throws {
        var queue = ScrobbleQueue()
        queue.add(Scrobble(item: song("a"), listenedAt: Date(timeIntervalSince1970: 1_000)))
        queue.add(Scrobble(item: song("b"), listenedAt: Date(timeIntervalSince1970: 2_000)))
        let data = try damaged(JSONEncoder().encode(queue)) { object in
            var pending = object["pending"] as? [Any] ?? []
            pending.insert(["title": 3], at: 0)
            object["pending"] = pending
        }
        XCTAssertEqual(try JSONDecoder().decode(ScrobbleQueue.self, from: data), queue)
    }
}
