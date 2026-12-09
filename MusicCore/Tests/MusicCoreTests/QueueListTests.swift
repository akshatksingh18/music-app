import Foundation
import XCTest
@testable import MusicCore

/// Whole albums and playlists into the queue (synthetic songs).
final class QueueListTests: XCTestCase {
    private func songs(_ ids: [String]) -> [MediaItem] { ids.map { MediaItem(kind: .song, title: $0, videoId: $0) } }

    func testPlayNextPutsTheListFirstInOrderAndAddPutsItLast() {
        var upNext = UpNext()
        upNext.add(songs(["q"])[0])
        XCTAssertEqual(upNext.playNext(songs(["a", "b"]) + [MediaItem(kind: .song, title: "No ID")]), 2)
        XCTAssertEqual(upNext.add(songs(["y", "z"])), 2)
        XCTAssertEqual(upNext.queued.compactMap(\.videoId), ["a", "b", "q", "y", "z"])
        XCTAssertEqual(upNext.next?.videoId, "a")
    }

    func testTheQueueStopsAtItsLimit() {
        var upNext = UpNext()
        let many = songs((0..<(UpNext.queueLimit + 20)).map { "s\($0)" })
        XCTAssertEqual(upNext.add(many), UpNext.queueLimit)
        XCTAssertEqual(upNext.playNext(songs(["late"])), 0)
        XCTAssertEqual(upNext.queued.count, UpNext.queueLimit)
    }
}
