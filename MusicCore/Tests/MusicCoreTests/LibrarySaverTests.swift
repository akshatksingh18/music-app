import Foundation
import MusicCore
import XCTest

/// The library is written off the main thread, in order, with bursts coalesced.
final class LibrarySaverTests: XCTestCase {
    /// What the saver reported, from its queue.
    private final class Reports: @unchecked Sendable {
        private let lock = NSLock()
        private var list: [String?] = []
        var values: [String?] { lock.lock(); defer { lock.unlock() }; return list }
        func add(_ value: String?) { lock.lock(); list.append(value); lock.unlock() }
    }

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

    func testAFailedWriteIsKeptReportedAndWrittenLater() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("saver-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let saver = LibrarySaver(url: folder.appendingPathComponent("library.json"))
        let reports = Reports()
        saver.onFailure = { reports.add($0) }
        var library = LocalLibrary()
        library.recordSearch("Amy")
        saver.save(library)
        saver.flush()
        XCTAssertTrue(saver.isFailing, "the folder is missing, so the write fails")
        XCTAssertEqual(saver.writes, 0)
        let failures = reports.values
        XCTAssertFalse(failures.isEmpty)
        XCTAssertTrue(failures.allSatisfy { $0 != nil }, "each failed try reports why (the store tells once)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        saver.flush()
        XCTAssertFalse(saver.isFailing)
        XCTAssertEqual(saver.writes, 1, "the kept change is written once it can be")
        XCTAssertEqual(try JSONDecoder().decode(LocalLibrary.self, from: Data(contentsOf: folder.appendingPathComponent("library.json"))).recentSearches, ["Amy"])
        XCTAssertEqual(reports.values.count, failures.count + 1)
        XCTAssertNil(reports.values.last ?? "x", "recovery is reported as nil")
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
