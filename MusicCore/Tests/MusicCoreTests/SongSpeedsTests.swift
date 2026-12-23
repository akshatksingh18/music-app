import Foundation
import XCTest
@testable import MusicCore

/// A speed kept for one song.
final class SongSpeedsTests: XCTestCase {
    func testKeepsReplacesAndForgets() throws {
        var speeds = SongSpeeds()
        XCTAssertTrue(speeds.isEmpty)
        speeds.set(1.25, for: "a")
        speeds.set(1, for: "b")
        speeds.set(1.5, for: "a")
        XCTAssertEqual(speeds.speed(of: "a"), 1.5)
        XCTAssertEqual(speeds.speed(of: "b"), 1, "normal can be a song's own speed")
        XCTAssertNil(speeds.speed(of: "c"))
        XCTAssertNil(speeds.speed(of: nil))
        XCTAssertEqual(try JSONDecoder().decode(SongSpeeds.self, from: JSONEncoder().encode(speeds)), speeds)
        speeds.set(nil, for: "a")
        XCTAssertNil(speeds.speed(of: "a"))
    }

    func testKeepsTheLastSetAndDropsADamagedOneAlone() throws {
        var speeds = SongSpeeds()
        for index in 0...SongSpeeds.limit { speeds.set(2, for: "v\(index)") }
        XCTAssertNil(speeds.speed(of: "v0"))
        XCTAssertEqual(speeds.speed(of: "v\(SongSpeeds.limit)"), 2)
        let damaged = Data(#"{"entries":[{"videoId":"a","speed":1.5},{"videoId":7},{"videoId":"b","speed":2}]}"#.utf8)
        let read = try JSONDecoder().decode(SongSpeeds.self, from: damaged)
        XCTAssertEqual(read.speed(of: "a"), 1.5)
        XCTAssertEqual(read.speed(of: "b"), 2)
    }
}
