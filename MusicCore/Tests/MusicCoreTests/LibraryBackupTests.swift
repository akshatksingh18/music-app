import Foundation
import XCTest
@testable import MusicCore

/// Library backup files and merging a backup into the phone's library (synthetic data).
final class LibraryBackupTests: XCTestCase {
    /// 2027-01-10 18:00 UTC.
    private let now = Date(timeIntervalSince1970: 1_799_604_000)

    private func song(_ id: String) -> MediaItem {
        MediaItem(kind: .song, title: "Song \(id)", artist: "Mira", videoId: id, duration: 180)
    }

    func testBackupRoundTripsAndPlainLibraryFilesAlsoRead() throws {
        var library = LocalLibrary()
        library.toggleLike(song("a"))
        library.createPlaylist(named: "Runs", items: [song("b"), song("c")], at: now)
        library.recordPlay(song("a"), at: now)
        library.recordSearch("mira")

        let data = try LibraryBackup(library: library, exportedAt: now).encoded()
        XCTAssertTrue(String(decoding: data, as: UTF8.self).contains("2027-01-10T18:00:00Z"))
        XCTAssertEqual(try LibraryBackup.library(from: data), library)

        let plain = try JSONEncoder().encode(library)
        XCTAssertEqual(try LibraryBackup.library(from: plain), library, "the app's own library.json restores too")

        XCTAssertThrowsError(try LibraryBackup.library(from: Data("{\"hello\":1}".utf8))) { error in
            XCTAssertEqual(error as? LibraryBackup.BackupError, .notABackup)
        }
        var future = LibraryBackup(library: library, exportedAt: now)
        future.version = 99
        XCTAssertThrowsError(try LibraryBackup.library(from: future.encoded())) { error in
            XCTAssertEqual(error as? LibraryBackup.BackupError, .newerVersion(99))
        }
    }

    func testMergeKeepsThePhonesLibraryAndAddsWhatIsMissing() {
        let shared = UUID()
        var phone = LocalLibrary()
        phone.liked = [song("a"), song("b")]
        phone.playlists = [LocalPlaylist(id: shared, name: "Old name", items: [song("a")], updated: now.addingTimeInterval(-100))]
        phone.history = [Play(item: song("a"), at: now.addingTimeInterval(-10))]
        phone.recentSearches = ["mira"]

        var backup = LocalLibrary()
        backup.liked = [song("b"), song("c")]
        backup.playlists = [
            LocalPlaylist(id: shared, name: "New name", items: [song("a"), song("b")], updated: now.addingTimeInterval(-50)),
            LocalPlaylist(name: "Only in backup", items: [song("c")], updated: now),
        ]
        backup.history = [
            Play(item: song("a"), at: now.addingTimeInterval(-10)), // same play: kept once
            Play(item: song("c"), at: now.addingTimeInterval(-5)),
            Play(item: song("d"), at: now.addingTimeInterval(-200 * 86_400)), // older than 90 days
        ]
        backup.recentSearches = ["MIRA", "lune"]

        let summary = phone.merge(backup, now: now)

        XCTAssertEqual(summary, MergeSummary(liked: 1, playlists: 1, plays: 1))
        XCTAssertEqual(phone.liked.compactMap(\.videoId), ["a", "b", "c"])
        XCTAssertEqual(phone.playlists.map(\.name), ["New name", "Only in backup"], "the newer edit of the same playlist wins")
        XCTAssertEqual(phone.history.compactMap(\.item.videoId), ["c", "a"])
        XCTAssertEqual(phone.recentSearches, ["mira", "lune"])

        let again = phone.merge(backup, now: now)
        XCTAssertTrue(again.isEmpty, "restoring the same backup twice adds nothing")
    }
}
