import Foundation
import XCTest
@testable import MusicCore

/// The other queue: queued songs set aside and switched back, kept across saving.
final class QueueAsideTests: XCTestCase {
    private func song(_ id: String) -> MediaItem { MediaItem(kind: .song, title: "Song \(id)", videoId: id) }

    func testSwitchingSetsAsideAndBringsBack() throws {
        var upNext = UpNext()
        upNext.add(song("a"))
        upNext.add(song("b"))
        upNext.switchQueues()
        XCTAssertTrue(upNext.queued.isEmpty)
        XCTAssertEqual(upNext.aside.map(\.videoId), ["a", "b"])
        XCTAssertNil(upNext.next, "nothing queued plays from the set-aside queue")

        upNext.add(song("c"))
        upNext.switchQueues()
        XCTAssertEqual(upNext.queued.map(\.videoId), ["a", "b"])
        XCTAssertEqual(upNext.aside.map(\.videoId), ["c"])

        let saved = try JSONDecoder().decode(UpNext.self, from: JSONEncoder().encode(upNext))
        XCTAssertEqual(saved.aside.map(\.videoId), ["c"])

        upNext.clearQueued()
        upNext.switchQueues()
        XCTAssertEqual(upNext.queued.map(\.videoId), ["c"])
        XCTAssertTrue(upNext.aside.isEmpty, "an empty queue is not kept as the other one")
    }

    func testAQueueSavedBeforeTheOtherQueueStillReads() throws {
        var upNext = UpNext()
        upNext.add(song("a"))
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(upNext)) as? [String: Any])
        json["asideStore"] = nil
        let saved = try JSONDecoder().decode(UpNext.self, from: JSONSerialization.data(withJSONObject: json))
        XCTAssertEqual(saved.queued.map(\.videoId), ["a"])
        XCTAssertTrue(saved.aside.isEmpty)
    }
}
