import Foundation
import XCTest
@testable import MusicCore

/// Repeat all on a shuffled phone list.
final class RepeatShuffledTests: XCTestCase {
    private let songs = (0..<30).map { MediaItem(kind: .song, title: "S\($0)", artist: "Artist \($0)", videoId: "s\($0)") }

    private func finished(shuffled: Bool) -> UpNext {
        var upNext = UpNext()
        upNext.startContext(Array(songs.dropFirst()), name: "Runs", first: songs[0], shuffled: shuffled)
        songs.dropFirst().forEach { upNext.started($0.videoId!) }
        return upNext
    }

    func testAShuffledListComesBackInANewOrder() {
        for _ in 0..<40 {
            var upNext = finished(shuffled: true)
            XCTAssertTrue(upNext.loopIfFinished(last: "s29"))
            XCTAssertEqual(Set(upNext.context.map(\.id)), Set(songs.map(\.id)))
            XCTAssertNotEqual(upNext.context.map(\.id), songs.map(\.id))
            XCTAssertNotEqual(upNext.context.first?.videoId, "s29", "not the song just played")
        }
    }

    func testAnOrderedListKeepsItsOrder() {
        var upNext = finished(shuffled: false)
        XCTAssertTrue(upNext.loopIfFinished(last: "s29"))
        XCTAssertEqual(upNext.context.map(\.id), songs.map(\.id))
    }

    func testShufflingThenAnotherListAndARelaunch() throws {
        var upNext = UpNext()
        upNext.startContext(songs, name: "Runs")
        XCTAssertNil(upNext.shuffledStore)
        upNext.shuffleContext()
        let saved = try JSONDecoder().decode(UpNext.self, from: JSONEncoder().encode(upNext))
        XCTAssertEqual(saved.shuffledStore, true, "kept for Resume")
        upNext.startContext(songs, name: "Album")
        XCTAssertNil(upNext.shuffledStore)
    }
}
