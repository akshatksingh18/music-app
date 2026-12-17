import Foundation
import XCTest
@testable import MusicCore

final class AccountSyncTests: XCTestCase {
    private let start = Date(timeIntervalSince1970: 1_800_000_000)
    private let listId = UUID(uuidString: "00000000-0000-0000-0000-0000000000A1")!

    private func song(_ id: String) -> MediaItem {
        MediaItem(kind: .song, title: "Song \(id)", artist: "Mira Vale", videoId: id)
    }

    private func library(liked: [String] = [], playlist: [String]? = nil, name: String = "Road trip") -> LocalLibrary {
        var library = LocalLibrary()
        library.liked = liked.map(song)
        if let playlist {
            library.playlists = [LocalPlaylist(id: listId, name: name, items: playlist.map(song), updated: start)]
        }
        return library
    }

    func testAFirstSyncSendsEverythingNewestLikeFirst() {
        let changes = AccountSync.changes(library: library(liked: ["c", "b", "a", "b"], playlist: ["x", "y", "x"]), mirror: AccountMirror())
        XCTAssertEqual(changes, [
            .createPlaylist(listId, name: "Road trip", about: "", videoIds: ["x", "y"]),
            .like("c"), .like("b"), .like("a"),
        ])
    }

    func testOnlyWhatChangedIsSent() {
        var mirror = AccountMirror()
        mirror.likes = ["a", "b"]
        mirror.playlists[listId.uuidString] = LinkedPlaylist(accountId: "PLsynthetic1", name: "Old name", about: "", videoIds: ["x", "y"])
        let changes = AccountSync.changes(library: library(liked: ["c", "a"], playlist: ["y", "z"]), mirror: mirror)
        XCTAssertEqual(changes, [
            .renamePlaylist(listId, accountId: "PLsynthetic1", name: "Road trip", about: ""),
            .addToPlaylist(listId, accountId: "PLsynthetic1", videoIds: ["z"]),
            .removeFromPlaylist(listId, accountId: "PLsynthetic1", videoIds: ["x"]),
            .unlike("b"),
            .like("c"),
        ])
    }

    func testPrivatePlaylistsStayOnThePhoneAndDeletedOnesGo() {
        var phone = library(playlist: ["x"])
        phone.playlists[0].playsPrivate = true
        XCTAssertEqual(AccountSync.changes(library: phone, mirror: AccountMirror()), [])
        var mirror = AccountMirror()
        mirror.playlists[listId.uuidString] = LinkedPlaylist(accountId: "PLsynthetic1", name: "Road trip", about: "", videoIds: ["x"])
        XCTAssertEqual(AccountSync.changes(library: LocalLibrary(), mirror: mirror), [.deletePlaylist(listId, accountId: "PLsynthetic1")])
    }

    func testBigPlaylistsGoInBatches() {
        let ids = (0..<250).map { "v\($0)" }
        let first = AccountSync.changes(library: library(playlist: ids), mirror: AccountMirror())
        guard case .createPlaylist(_, _, _, let sent) = first.first else { return XCTFail("no create") }
        XCTAssertEqual(sent.count, AccountSync.batch)
        var mirror = AccountMirror()
        AccountSync.apply(first[0], to: &mirror, createdId: "VLPLsynthetic2")
        XCTAssertEqual(mirror.playlists[listId.uuidString]?.accountId, "PLsynthetic2", "the browse prefix goes")
        let rest = AccountSync.changes(library: library(playlist: ids), mirror: mirror)
        XCTAssertEqual(rest.map(\.summary), ["Adding 100 songs to a playlist", "Adding 50 songs to a playlist"])
    }

    func testSavedListsGoUpButNotThePhonePlaylistsOwnCopies() {
        var phone = LocalLibrary()
        phone.saved = [
            MediaItem(kind: .album, title: "Album", playlistId: "OLAK5uy_synthetic", browseId: "MPREb_synthetic"),
            MediaItem(kind: .playlist, title: "Mine", playlistId: "VLPLsynthetic1"),
            MediaItem(kind: .album, title: "No list ID", browseId: "MPREb_other"),
        ]
        var mirror = AccountMirror()
        mirror.playlists[listId.uuidString] = LinkedPlaylist(accountId: "PLsynthetic1", name: "Mine", about: "", videoIds: [])
        mirror.saved = ["PLgone"]
        let changes = AccountSync.changes(library: phone, mirror: mirror)
        XCTAssertEqual(changes, [.deletePlaylist(listId, accountId: "PLsynthetic1"), .save("OLAK5uy_synthetic"), .unsave("PLgone")])
    }

    func testLargeRemovalsWaitAndCanBeForgotten() {
        var mirror = AccountMirror()
        mirror.likes = Set((0..<30).map { "v\($0)" })
        let changes = AccountSync.changes(library: LocalLibrary(), mirror: mirror)
        XCTAssertEqual(AccountSync.held(changes), "Sync would unlike 30 songs on the account.")
        XCTAssertNil(AccountSync.held(Array(changes.prefix(5))), "a few unlikes go straight out")
        XCTAssertTrue(changes.allSatisfy(\.removes))
        XCTAssertFalse(AccountChange.like("v").removes)
        AccountSync.forgetRemovals(changes, in: &mirror)
        XCTAssertTrue(mirror.likes.isEmpty)
        XCTAssertEqual(AccountSync.changes(library: LocalLibrary(), mirror: mirror), [])
    }

    func testAccountLikesComeInOnceAndUnlikesOnThePhoneStay() {
        var phone = library(liked: ["a"])
        var mirror = AccountMirror()
        mirror.likes = ["gone"]
        let added = AccountSync.mergeLikes([song("b"), song("a"), song("gone")], into: &phone, mirror: &mirror)
        XCTAssertEqual(added, 1)
        XCTAssertEqual(phone.liked.compactMap(\.videoId), ["a", "b"], "the first read goes to the end")
        XCTAssertEqual(mirror.likes, ["a", "b", "gone"])
        XCTAssertEqual(AccountSync.changes(library: phone, mirror: mirror), [.unlike("gone")], "unliked on the phone, so unliked there")
        AccountSync.mergeLikes([song("new"), song("b")], into: &phone, mirror: &mirror)
        XCTAssertEqual(phone.liked.first?.videoId, "new", "later ones go to the top")
        XCTAssertFalse(AccountSync.hasUnseen([song("new"), song("a")], library: phone, mirror: mirror))
        XCTAssertTrue(AccountSync.hasUnseen([song("other")], library: phone, mirror: mirror))
    }

    func testWritesAreSpacedAndCappedPerDay() {
        XCTAssertNil(AccountSync.nextWrite(after: [], now: start))
        XCTAssertEqual(AccountSync.nextWrite(after: [start], now: start.addingTimeInterval(1)), start.addingTimeInterval(AccountSync.spacing))
        let day = (0..<AccountSync.dailyWrites).map { start.addingTimeInterval(Double($0) * 60) }
        XCTAssertEqual(AccountSync.nextWrite(after: day, now: start.addingTimeInterval(20_000)), start.addingTimeInterval(AccountSync.day))
        var mirror = AccountMirror()
        mirror.writes = [start]
        mirror.noteWrite(at: start.addingTimeInterval(AccountSync.day + 1))
        XCTAssertEqual(mirror.writes.count, 1, "writes older than a day are forgotten")
    }

    func testRequestsMatchTheWebsites() throws {
        let like = try XCTUnwrap(AccountSync.request(for: .like("v1")))
        XCTAssertEqual(like.endpoint, "like/like")
        XCTAssertEqual((like.body["target"] as? [String: Any])?["videoId"] as? String, "v1")
        let create = try XCTUnwrap(AccountSync.request(for: .createPlaylist(listId, name: "A", about: "", videoIds: ["v1"])))
        XCTAssertEqual(create.endpoint, "playlist/create")
        XCTAssertEqual(create.body["privacyStatus"] as? String, "PRIVATE")
        let remove = try XCTUnwrap(AccountSync.request(for: .removeFromPlaylist(listId, accountId: "VLPL1", videoIds: ["v1", "v2"]),
                                                       setVideoIds: ["v1": ["S1"]]))
        XCTAssertEqual(remove.body["playlistId"] as? String, "PL1")
        let actions = try XCTUnwrap(remove.body["actions"] as? [[String: Any]])
        XCTAssertEqual(actions.count, 1)
        XCTAssertEqual(actions[0]["setVideoId"] as? String, "S1")
        XCTAssertNil(AccountSync.request(for: .removeFromPlaylist(listId, accountId: "PL1", videoIds: ["v2"])), "nothing of it is there")
        let rename = try XCTUnwrap(AccountSync.request(for: .renamePlaylist(listId, accountId: "PL1", name: "B", about: "")))
        XCTAssertEqual((rename.body["actions"] as? [[String: Any]])?.count, 1, "an empty description is not sent")
        XCTAssertEqual(AccountSync.accountName("  <Mix> "), "Mix")
    }

    func testAnswersAreRead() {
        let create = AccountChange.createPlaylist(listId, name: "A", about: "", videoIds: [])
        XCTAssertEqual(AccountSync.answer(to: create, ["playlistId": "PLnew"]), .done(createdId: "PLnew"))
        XCTAssertEqual(AccountSync.answer(to: create, [String: Any]()), .refused("no playlist in the answer"))
        let add = AccountChange.addToPlaylist(listId, accountId: "PL1", videoIds: ["v"])
        XCTAssertEqual(AccountSync.answer(to: add, ["status": "STATUS_SUCCEEDED"]), .done(createdId: nil))
        XCTAssertEqual(AccountSync.answer(to: add, ["status": "STATUS_FAILED"]), .refused("YouTube Music answered STATUS_FAILED"))
        let gated: [String: Any] = ["actions": [["showEngagementPanelEndpoint": ["panel": 1]]]]
        XCTAssertEqual(AccountSync.answer(to: .like("v"), gated), .refused("YouTube Music asked to confirm"))
        XCTAssertEqual(AccountSync.answer(to: .like("v"), [String: Any]()), .done(createdId: nil))
    }

    func testEntriesOfAnAccountPlaylistAreFound() throws {
        let json = #"""
        {"contents": [
          {"musicResponsiveListItemRenderer": {
            "playlistItemData": {"videoId": "v1", "playlistSetVideoId": "S1"},
            "menu": {"menuRenderer": {"items": [{"menuServiceItemRenderer": {"serviceEndpoint": {"playlistEditEndpoint": {
              "actions": [{"action": "ACTION_REMOVE_VIDEO", "setVideoId": "S1", "removedVideoId": "v1"}]}}}}]}}}},
          {"musicResponsiveListItemRenderer": {"playlistItemData": {"videoId": "v1", "playlistSetVideoId": "S2"}}}
        ]}
        """#
        let page = try JSONSerialization.jsonObject(with: Data(json.utf8))
        XCTAssertEqual(AccountSync.setVideoIds(in: page), ["v1": ["S1", "S2"]])
    }

    func testOldMirrorFilesStillRead() throws {
        let mirror = try JSONDecoder().decode(AccountMirror.self, from: Data(#"{"likes":["a"]}"#.utf8))
        XCTAssertEqual(mirror.likes, ["a"])
        XCTAssertFalse(mirror.readLikes)
    }
}
