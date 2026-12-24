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
        phone.recentFound = [song("a")]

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
        backup.recentFound = [song("a"), song("d")]

        let summary = phone.merge(backup, now: now)

        XCTAssertEqual(summary, MergeSummary(liked: 1, playlists: 1, plays: 1))
        XCTAssertEqual(phone.liked.compactMap(\.videoId), ["a", "b", "c"])
        XCTAssertEqual(phone.playlists.map(\.name), ["New name", "Only in backup"], "the newer edit of the same playlist wins")
        XCTAssertEqual(phone.history.compactMap(\.item.videoId), ["c", "a"])
        XCTAssertEqual(phone.recentSearches, ["mira", "lune"])
        XCTAssertEqual(phone.recentFound, [song("a"), song("d")])

        let again = phone.merge(backup, now: now)
        XCTAssertTrue(again.isEmpty, "restoring the same backup twice adds nothing")
    }
}

/// Hidden songs, pinned and copied playlists, and reading libraries saved by older versions.
final class LibraryUpkeepTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_799_604_000)

    private func song(_ id: String) -> MediaItem {
        MediaItem(kind: .song, title: "Song \(id)", artist: "Mira", videoId: id, duration: 180)
    }

    func testOlderLibraryFilesStillReadWithNewFieldsEmpty() throws {
        // Saved by 0.9.0: no hidden songs, playlists without "pinned".
        let old = """
        {"liked":[],"history":[],"recentSearches":["mira"],
         "playlists":[{"id":"6F9619FF-8B86-D011-B42D-00C04FC964FF","name":"Runs","items":[],"updated":0}]}
        """
        let library = try JSONDecoder().decode(LocalLibrary.self, from: Data(old.utf8))
        XCTAssertEqual(library.recentSearches, ["mira"])
        XCTAssertEqual(library.playlists.map(\.name), ["Runs"])
        XCTAssertFalse(library.playlists[0].pinned)
        XCTAssertEqual(library.hidden, [])
        XCTAssertEqual(try LibraryBackup.library(from: Data(old.utf8)), library)

        var changed = library
        changed.toggleHidden(song("x"))
        changed.togglePin(library.playlists[0].id)
        let again = try JSONDecoder().decode(LocalLibrary.self, from: JSONEncoder().encode(changed))
        XCTAssertEqual(again, changed, "new fields survive a save")
    }

    func testHiddenSongsLeaveListsAndToggleBack() {
        var library = LocalLibrary()
        XCTAssertTrue(library.toggleHidden(song("b")))
        XCTAssertTrue(library.isHidden("b"))
        XCTAssertEqual(library.playable([song("a"), song("b"), song("c")]).compactMap(\.videoId), ["a", "c"])
        XCTAssertFalse(library.toggleHidden(song("b")))
        XCTAssertFalse(library.isHidden("b"))
        XCTAssertFalse(library.isHidden(nil))
    }

    func testPinnedPlaylistsComeFirstAndCopiesFollowTheOriginal() throws {
        var library = LocalLibrary()
        let first = library.createPlaylist(named: "One", items: [song("a")], at: now)
        let second = library.createPlaylist(named: "Two", at: now) // newest is inserted first
        XCTAssertEqual(library.orderedPlaylists.map(\.name), ["Two", "One"])
        library.togglePin(first)
        XCTAssertEqual(library.orderedPlaylists.map(\.name), ["One", "Two"])

        let copy = try XCTUnwrap(library.duplicatePlaylist(first, at: now))
        XCTAssertNotEqual(copy, first)
        XCTAssertEqual(library.playlists.map(\.name), ["Two", "One", "One copy"])
        let made = try XCTUnwrap(library.playlists.first { $0.id == copy })
        XCTAssertEqual(made.items.compactMap(\.videoId), ["a"])
        XCTAssertFalse(made.pinned, "a copy starts unpinned")
        XCTAssertNotNil(library.playlists.first { $0.id == second })
        XCTAssertNil(library.duplicatePlaylist(UUID(), at: now))
    }

    func testMergeAddsHiddenSongs() {
        var phone = LocalLibrary()
        phone.hidden = [song("a")]
        var backup = LocalLibrary()
        backup.hidden = [song("a"), song("b")]
        _ = phone.merge(backup, now: now)
        XCTAssertEqual(phone.hidden.compactMap(\.videoId), ["a", "b"])
    }

    func testStatsCountPlaysPerHour() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let plays = [0.0, 60, 3_600 * 3].map { Play(item: song("a"), at: now.addingTimeInterval(-$0)) }
        let stats = ListeningStats(history: plays, days: 7, now: now, calendar: calendar)
        XCTAssertEqual(stats.hours.count, 24)
        XCTAssertEqual(stats.hours[18], 1)
        XCTAssertEqual(stats.hours[17], 1)
        XCTAssertEqual(stats.hours[15], 1)
        XCTAssertEqual(stats.busiestHour, 15)
    }
}
