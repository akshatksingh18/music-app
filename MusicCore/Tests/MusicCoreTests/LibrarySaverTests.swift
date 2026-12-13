import Foundation
import MusicCore
import XCTest

/// The library is written off the main thread, in order, with bursts coalesced.
final class LibrarySaverTests: XCTestCase {
    private var file: URL!

    override func setUp() {
        file = FileManager.default.temporaryDirectory.appendingPathComponent("saver-\(UUID().uuidString).json")
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: file)
    }

    private func read() throws -> LocalLibrary {
        try JSONDecoder().decode(LocalLibrary.self, from: Data(contentsOf: file))
    }

    func testTheLastChangeIsWhatStays() throws {
        let saver = LibrarySaver(url: file)
        var library = LocalLibrary()
        for index in 0..<200 {
            _ = library.like([MediaItem(kind: .song, title: "\(index)", videoId: "v\(index)")])
            saver.save(library)
        }
        saver.flush()
        XCTAssertEqual(try read(), library)
        XCTAssertLessThan(saver.writes, 200, "a burst is coalesced")
        XCTAssertGreaterThan(saver.writes, 0)
    }

    func testFlushWithNothingPendingWritesNothing() {
        let saver = LibrarySaver(url: file)
        saver.flush()
        XCTAssertEqual(saver.writes, 0)
        XCTAssertFalse(FileManager.default.fileExists(atPath: file.path))
    }

    func testASaveAfterAFlushIsWrittenToo() throws {
        let saver = LibrarySaver(url: file)
        var library = LocalLibrary()
        saver.save(library)
        saver.flush()
        library.recordSearch("Amy")
        saver.save(library)
        saver.flush()
        XCTAssertEqual(try read().recentSearches, ["Amy"])
    }
}
