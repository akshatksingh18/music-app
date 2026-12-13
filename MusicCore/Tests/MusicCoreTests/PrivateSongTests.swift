import Foundation
import MusicCore
import XCTest

final class PrivateSongTests: XCTestCase {
    private let song = MediaItem(kind: .song, title: "A", videoId: "a")

    func testTogglesAndKeepsTheNewest() {
        var library = LocalLibrary()
        XCTAssertTrue(library.togglePrivateSong(song))
        XCTAssertTrue(library.isPrivateSong("a"))
        XCTAssertFalse(library.isPrivateSong(nil))
        XCTAssertFalse(library.togglePrivateSong(song))
        XCTAssertFalse(library.isPrivateSong("a"))
        for index in 0...LocalLibrary.privateSongLimit {
            library.togglePrivateSong(MediaItem(kind: .song, title: "\(index)", videoId: "v\(index)"))
        }
        XCTAssertEqual(library.privateSongs.count, LocalLibrary.privateSongLimit)
        XCTAssertFalse(library.isPrivateSong("v0"), "the oldest goes")
    }

    func testSurvivesSavingAndMerging() throws {
        var library = LocalLibrary()
        library.togglePrivateSong(song)
        let data = try JSONEncoder().encode(library)
        XCTAssertTrue(try JSONDecoder().decode(LocalLibrary.self, from: data).isPrivateSong("a"))
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        object.removeValue(forKey: "privateSongs")
        let old = try JSONSerialization.data(withJSONObject: object)
        XCTAssertTrue(try JSONDecoder().decode(LocalLibrary.self, from: old).privateSongs.isEmpty)
        var other = LocalLibrary()
        _ = other.merge(library, now: Date())
        _ = other.merge(library, now: Date())
        XCTAssertEqual(other.privateSongs.map(\.videoId), ["a"])
    }
}
