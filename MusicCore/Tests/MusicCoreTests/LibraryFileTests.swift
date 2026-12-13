import Foundation
import MusicCore
import XCTest

final class LibraryFileTests: XCTestCase {
    private var folder: URL!
    private var file: URL { folder.appendingPathComponent("library.json") }

    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: folder)
    }

    func testMissingAndReadable() throws {
        guard case .missing = LibraryFile.load(from: file, now: Date()) else { return XCTFail("no file yet") }
        var library = LocalLibrary()
        _ = library.like([MediaItem(kind: .song, title: "A", videoId: "a")])
        try JSONEncoder().encode(library).write(to: file)
        guard case .library(let read) = LibraryFile.load(from: file, now: Date()) else { return XCTFail("readable") }
        XCTAssertEqual(read.liked.compactMap(\.videoId), ["a"])
    }

    func testAFileThatCannotBeOpenedIsLeftAsItIs() throws {
        var library = LocalLibrary()
        _ = library.like([MediaItem(kind: .song, title: "A", videoId: "a")])
        let saved = try JSONEncoder().encode(library)
        try saved.write(to: file)
        let files = FileManager.default
        try files.setAttributes([.posixPermissions: 0], ofItemAtPath: file.path)
        defer { try? files.setAttributes([.posixPermissions: 0o644], ofItemAtPath: file.path) }
        try XCTSkipIf(files.isReadableFile(atPath: file.path), "running as root: every file opens")
        guard case .locked = LibraryFile.load(from: file, now: Date()) else { return XCTFail("left to read later") }
        XCTAssertTrue(files.fileExists(atPath: file.path), "not moved aside")
        XCTAssertEqual(LibraryFile.kept(beside: file), [])
        try files.setAttributes([.posixPermissions: 0o644], ofItemAtPath: file.path)
        guard case .library(var read) = LibraryFile.load(from: file, now: Date()) else { return XCTFail("read once open") }
        XCTAssertEqual(read.liked.compactMap(\.videoId), ["a"])
        var meanwhile = LocalLibrary()
        _ = meanwhile.like([MediaItem(kind: .song, title: "B", videoId: "b")])
        _ = read.merge(meanwhile, now: Date())
        XCTAssertEqual(read.liked.compactMap(\.videoId), ["a", "b"], "a like made while locked is kept")
    }

    func testAnUnreadableFileIsKeptNotLost() throws {
        let damaged = Data("{\"liked\": [{\"oops\"".utf8)
        try damaged.write(to: file)
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        guard case .unreadable(let kept?) = LibraryFile.load(from: file, now: now) else { return XCTFail("kept") }
        XCTAssertFalse(FileManager.default.fileExists(atPath: file.path), "moved out of the way of the next save")
        XCTAssertEqual(try Data(contentsOf: kept), damaged)
        XCTAssertEqual(LibraryFile.kept(beside: file), [kept])
        try damaged.write(to: file)
        guard case .unreadable(let second?) = LibraryFile.load(from: file, now: now) else { return XCTFail("kept again") }
        XCTAssertNotEqual(second, kept, "the same second gets its own name")
    }

    func testAPartlyDamagedFileIsReadAndCopied() throws {
        var library = LocalLibrary()
        _ = library.like([MediaItem(kind: .song, title: "A", videoId: "a"), MediaItem(kind: .song, title: "B", videoId: "b")])
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(library)) as? [String: Any])
        var liked = try XCTUnwrap(object["liked"] as? [Any])
        liked[0] = 42
        object["liked"] = liked
        let original = try JSONSerialization.data(withJSONObject: object)
        try original.write(to: file)
        guard case .partly(let read, let dropped, let kept?) = LibraryFile.load(from: file, now: Date()) else {
            return XCTFail("read with one entry left out")
        }
        XCTAssertEqual(read.liked.compactMap(\.videoId), ["b"])
        XCTAssertEqual(dropped, 1)
        XCTAssertEqual(try Data(contentsOf: kept), original, "the file as it was")
        XCTAssertEqual(try Data(contentsOf: file), original, "left in place to be saved over")
    }

    func testOnlyTheNewestCopiesStay() throws {
        for index in 0..<(LibraryFile.keptLimit + 2) {
            try Data("x".utf8).write(to: file)
            _ = LibraryFile.load(from: file, now: Date(timeIntervalSince1970: 1_800_000_000 + Double(index) * 60))
        }
        let kept = LibraryFile.kept(beside: file)
        XCTAssertEqual(kept.count, LibraryFile.keptLimit)
        XCTAssertEqual(kept.first?.lastPathComponent, "library-unreadable-20270115-080200.json", "the two oldest went")
    }
}
