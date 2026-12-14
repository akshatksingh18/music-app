import Foundation
import MusicCore
import XCTest

/// Long-mix places and list progress read late (before the first unlock settings read empty)
/// keep what was saved and what was noted since.
final class LateReadTests: XCTestCase {
    private let start = Date(timeIntervalSince1970: 1_000_000)

    func testLongMixPlacesReadLateKeepTheSavedAndTheNewerOnes() {
        var saved = LongPlaces()
        saved.note(videoId: "mixA", position: 600, duration: 3600, at: start)
        saved.note(videoId: "mixB", position: 900, duration: 3600, at: start)
        var noted = LongPlaces()
        noted.note(videoId: "mixA", position: 1800, duration: 3600, at: start.addingTimeInterval(60))
        noted.note(videoId: "mixC", position: 300, duration: 3600, at: start.addingTimeInterval(120))

        let merged = noted.recovered(saved)
        XCTAssertEqual(merged.place(of: "mixA"), 1800, "the place noted since wins")
        XCTAssertEqual(merged.place(of: "mixB"), 900, "a saved place is kept")
        XCTAssertEqual(merged.place(of: "mixC"), 300)
        XCTAssertEqual(merged.places.map(\.videoId), ["mixC", "mixA", "mixB"], "newest first, each once")
    }

    func testLongMixPlacesStayCappedWhenMerged() {
        var saved = LongPlaces()
        for index in 0..<LongPlaces.limit {
            saved.note(videoId: "old\(index)", position: 600, duration: 3600, at: start)
        }
        var noted = LongPlaces()
        noted.note(videoId: "new", position: 600, duration: 3600, at: start)
        let merged = noted.recovered(saved)
        XCTAssertEqual(merged.places.count, LongPlaces.limit)
        XCTAssertEqual(merged.places.first?.videoId, "new")
    }

    func testListProgressReadLateKeepsTheSavedAndTheNewerOnes() {
        var saved = ListProgress()
        saved.played("song1", inList: "liked")
        saved.played("song2", inList: "road trip")
        var noted = ListProgress()
        noted.played("song9", inList: "liked")

        let merged = noted.recovered(saved)
        XCTAssertEqual(merged.last, ["liked": "song9", "road trip": "song2"])
    }
}
