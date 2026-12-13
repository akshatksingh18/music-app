import Foundation
import XCTest
@testable import MusicCore

/// Songs you skip: kept 90 days, counted from three skips, blocked songs left out, a rate from
/// 20 songs, cleared with the history and read from files saved before skips existed.
final class SkipsTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private func song(_ id: String) -> MediaItem { MediaItem(kind: .song, title: "Song \(id)", artist: "Amy", videoId: id) }
    private func ago(_ days: Double) -> Date { now.addingTimeInterval(-days * 86_400) }

    func testMostSkipped() {
        var library = LocalLibrary()
        for day in [1.0, 2, 4, 5] { library.recordSkip(song("a"), at: ago(day)) }
        for day in [5.0, 6, 7] { library.recordSkip(song("b"), at: ago(day)) }
        for day in [0.5, 1.5, 2.5] { library.recordSkip(song("c"), at: ago(day)) }
        for day in [1.0, 2] { library.recordSkip(song("d"), at: ago(day)) }
        library.recordSkip(MediaItem(kind: .song, title: "No ID"), at: ago(1))
        let top = library.mostSkipped(days: 30, now: now)
        XCTAssertEqual(top.map { $0.item.videoId }, ["a", "c", "b"], "most first, then the most recent")
        XCTAssertEqual(top.map(\.plays), [4, 3, 3])
        XCTAssertEqual(library.mostSkipped(days: 3, now: now).map { $0.item.videoId }, ["c"])
        library.toggleHidden(song("a"))
        XCTAssertEqual(library.mostSkipped(days: 30, now: now).map { $0.item.videoId }, ["c", "b"])
    }

    func testKeptNinetyDaysAndCapped() {
        var library = LocalLibrary()
        library.recordSkip(song("old"), at: ago(100))
        library.recordSkip(song("new"), at: now)
        XCTAssertEqual(library.skips.map { $0.item.videoId }, ["new"])
        for index in 0...LocalLibrary.skipLimit { library.recordSkip(song("s\(index)"), at: now) }
        XCTAssertEqual(library.skips.count, LocalLibrary.skipLimit)
    }

    func testRate() {
        var library = LocalLibrary()
        for index in 0..<5 { library.recordSkip(song("s\(index)"), at: ago(1)) }
        XCTAssertNil(library.skipRate(days: 30, now: now), "too few songs")
        for index in 0..<15 { library.recordPlay(song("p\(index)"), at: ago(2)) }
        XCTAssertEqual(library.skipRate(days: 30, now: now), 25)
        library.recordSkip(song("x"), at: ago(40))
        XCTAssertEqual(library.skipRate(days: 30, now: now), 25, "outside the period")
    }

    func testClearedAndOlderFiles() throws {
        var library = LocalLibrary()
        library.recordSkip(song("a"), at: now)
        let data = try JSONEncoder().encode(library)
        XCTAssertEqual(try JSONDecoder().decode(LocalLibrary.self, from: data).skips.count, 1)
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        object.removeValue(forKey: "skips")
        XCTAssertTrue(try JSONDecoder().decode(LocalLibrary.self, from: JSONSerialization.data(withJSONObject: object)).skips.isEmpty)
        library.clearHistory()
        XCTAssertTrue(library.skips.isEmpty)
    }
}
