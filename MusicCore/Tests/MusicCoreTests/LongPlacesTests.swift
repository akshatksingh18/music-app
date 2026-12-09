import Foundation
import XCTest
@testable import MusicCore

/// Carrying on in long mixes.
final class LongPlacesTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private let hour: Double = 3_600

    func testRemembersLongTracksOnlyAndForgetsFinishedOnes() {
        var places = LongPlaces()
        XCTAssertFalse(places.note(videoId: "song", position: 120, duration: 240, at: now), "a normal song is not kept")
        XCTAssertTrue(places.note(videoId: "mix", position: 600, duration: hour, at: now))
        XCTAssertEqual(places.place(of: "mix"), 600)
        XCTAssertFalse(places.note(videoId: "mix", position: 5, duration: hour, at: now), "the first minute changes nothing")
        XCTAssertEqual(places.place(of: "mix"), 600)
        XCTAssertTrue(places.note(videoId: "mix", position: 1_800, duration: hour, at: now))
        XCTAssertEqual(places.place(of: "mix"), 1_800)
        XCTAssertTrue(places.note(videoId: "mix", position: hour - 30, duration: hour, at: now), "the last minute forgets it")
        XCTAssertNil(places.place(of: "mix"))
        XCTAssertNil(places.place(of: nil))
    }

    func testKeepsTheNewestThirty() {
        var places = LongPlaces()
        for index in 0..<(LongPlaces.limit + 5) {
            places.note(videoId: "m\(index)", position: 300, duration: hour, at: now.addingTimeInterval(Double(index)))
        }
        XCTAssertEqual(places.places.count, LongPlaces.limit)
        XCTAssertEqual(places.places.first?.videoId, "m\(LongPlaces.limit + 4)")
        XCTAssertNil(places.place(of: "m0"))
    }
}
