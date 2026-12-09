import Foundation
import XCTest
@testable import MusicCore

/// The phone list and queue saved across a relaunch and brought back by Resume.
final class UpNextRestoreTests: XCTestCase {
    private func song(_ id: String) -> MediaItem { MediaItem(kind: .song, title: "Song \(id)", videoId: id) }

    private func playingList() -> UpNext {
        var upNext = UpNext()
        upNext.startContext(["b", "c", "d"].map(song), name: "Runs", first: song("a"))
        upNext.nowPlaying(song("a"))
        upNext.started("b")
        upNext.nowPlaying(song("b"))
        upNext.add(song("q"))
        return upNext
    }

    func testTheListAndQueueSurviveSavingAndComeBackForTheSameSong() throws {
        let saved = try JSONDecoder().decode(UpNext.self, from: JSONEncoder().encode(playingList()))
        XCTAssertEqual(saved, playingList())
        var fresh = UpNext()
        XCTAssertTrue(fresh.restore(saved, resuming: "b"))
        XCTAssertEqual(fresh.contextName, "Runs")
        XCTAssertEqual(fresh.next?.videoId, "q", "the queued song first")
        XCTAssertEqual(fresh.context.compactMap(\.videoId), ["c", "d"])
        XCTAssertEqual(fresh.previous.compactMap(\.videoId), ["a"], "Previous still goes back")
        fresh.nowPlaying(song("b"))
        XCTAssertEqual(fresh.previous.compactMap(\.videoId), ["a"], "the resumed song is not pushed twice")
        XCTAssertEqual(fresh.fullContext.compactMap(\.videoId), ["a", "b", "c", "d"], "Repeat all still has the whole list")
    }

    func testADifferentSongLeavesItEmpty() {
        var fresh = UpNext()
        XCTAssertFalse(fresh.restore(playingList(), resuming: "z"))
        XCTAssertEqual(fresh, UpNext())
        XCTAssertFalse(fresh.restore(UpNext(), resuming: "b"), "nothing was playing")
    }
}
