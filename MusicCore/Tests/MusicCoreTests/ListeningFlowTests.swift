import Foundation
import XCTest
@testable import MusicCore

final class ListeningFlowTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 5_000_000)
    private let track = MediaItem(kind: .song, title: "Blue Hour", videoId: "one")
    private let second = MediaItem(kind: .song, title: "Blue Hour", videoId: "two")

    func testMixesMoveUpOnlyInTheDefaultOrder() {
        let order = HomeSection.ordered(in: "")
        XCTAssertEqual(Array(order.prefix(3)), [.jumpBackIn, .madeForYou, .speedDial])
        let custom = [HomeSection.speedDial, .yourMonth, .madeForYou]
        XCTAssertEqual(Array(HomeSection.ordered(in: HomeSection.storing(order: custom)).prefix(3)), custom)
    }

    func testPlaylistOnlySaveIsCheckedAndUnlikingKeepsLists() throws {
        var library = LocalLibrary()
        let id = library.createPlaylist(named: "One", at: now)
        let before = SongMembership(track, in: library)
        var draft = before
        draft.playlists.insert(id)
        XCTAssertNil(library.applyMembership(track, from: before, to: before, likeAdds: false, at: now))
        let edit = try XCTUnwrap(library.applyMembership(track, from: before, to: draft, likeAdds: false, at: now))
        XCTAssertTrue(SongMembership(track, in: library).saved)
        XCTAssertFalse(library.isLiked("one"))
        library.undoMembership(edit, at: now)
        XCTAssertFalse(SongMembership(track, in: library).saved)

        library.like([track])
        library.add(track, toPlaylist: id, at: now)
        let liked = SongMembership(track, in: library)
        _ = library.applyMembership(track, from: liked, to: draft, likeAdds: false, at: now)
        XCTAssertEqual(SongMembership(track, in: library), draft)
    }

    func testMultiSaveRespectsAutomaticLikesAndUndoKeepsInterveningChanges() throws {
        var library = LocalLibrary()
        let collect = library.createPlaylist(named: "Likes", at: now)
        library.playlists[0].collectsLikes = true
        let a = library.createPlaylist(named: "A", at: now)
        let b = library.createPlaylist(named: "B", at: now)
        library.playlists[0].playsPrivate = true
        let before = SongMembership(track, in: library)
        var draft = before
        draft.playlists = [a, b]
        let edit = try XCTUnwrap(library.applyMembership(track, from: before, to: draft, likeAdds: true, at: now))
        let result = SongMembership(track, in: library)
        XCTAssertEqual(result.playlists, [a, b, collect])
        XCTAssertTrue(result.liked)
        XCTAssertTrue(library.keepsPlayPrivate(track, inList: LocalLibrary.phoneListId(b)))
        library.add(second, toPlaylist: b, at: now)
        library.recordPlay(second, at: now)
        library.undoMembership(edit, at: now)
        XCTAssertEqual(SongMembership(track, in: library), before)
        XCTAssertTrue(library.playlist(b, contains: "two"))
        XCTAssertEqual(library.history.first?.item, second)
    }

    func testMembershipDoesNotRevertExternalChangesOrLosePositions() throws {
        var library = LocalLibrary()
        let id = library.createPlaylist(named: "A", items: [second, track], at: now)
        let before = SongMembership(track, in: library)
        var draft = before
        draft.playlists.remove(id)
        let external = library.createPlaylist(named: "B", items: [track], at: now)
        let edit = try XCTUnwrap(library.applyMembership(track, from: before, to: draft, newName: "New", likeAdds: false, at: now))
        XCTAssertFalse(library.playlist(id, contains: "one"))
        XCTAssertTrue(library.playlist(external, contains: "one"))
        XCTAssertEqual(library.playlists.first?.name, "New")
        library.undoMembership(edit, at: now)
        XCTAssertEqual(library.playlists.count, 2)
        XCTAssertEqual(library.playlists.last?.items, [second, track])
        XCTAssertTrue(library.playlist(external, contains: "one"))
    }

    func testUndoLeavesNewPlaylistWhenItsPrivacyHasChanged() throws {
        var library = LocalLibrary()
        let before = SongMembership(track, in: library)
        let edit = try XCTUnwrap(library.applyMembership(track, from: before, to: before,
                                                          newName: "New", likeAdds: false, at: now))
        let id = try XCTUnwrap(library.playlists.first?.id)
        library.playlists[0].playsPrivate = true
        library.undoMembership(edit, at: now)
        XCTAssertEqual(library.playlists.first?.id, id)
        XCTAssertEqual(library.playlists.first?.playsPrivate, true)
        XCTAssertFalse(library.playlist(id, contains: "one"))
    }

    func testSearchKeepsRecordingsDistinctAndFindsOfflineDownloadsBeyondFirstFour() {
        var library = LocalLibrary()
        library.liked = [track, second] + (3...8).map { MediaItem(kind: .song, title: "Blue", videoId: String($0)) }
        let local = library.search("blue")
        let offline = local.matching(.all, offline: true, downloaded: ["8"])
        XCTAssertEqual(offline.songs.map(\.id), ["8"])
        XCTAssertEqual(local.matching(.all, offline: false, downloaded: []).songs.count, 4)
        XCTAssertTrue(local.matching(.artists, offline: false, downloaded: []).songs.isEmpty)
        var remote = SearchResults(top: track)
        remote.songs = [track, second, second]
        remote.videos = [second]
        let merged = remote.excluding([track.id])
        XCTAssertNil(merged.top)
        XCTAssertEqual(merged.songs, [second])
        XCTAssertTrue(merged.videos.isEmpty)
    }

    func testSnapshotsAreSeparateFromAutoDownloadAndReadOlderFiles() throws {
        let data = Data(#"{"known":{"phone:liked":["one"]}}"#.utf8)
        var lists = try JSONDecoder().decode(DownloadedLists.self, from: data)
        XCTAssertTrue(lists.collections.isEmpty)
        let album = OfflineGroup(id: "album", title: "A", kind: .album, ids: ["two", "one", "one"])
        lists.remember(album)
        lists.remember(album)
        XCTAssertEqual(lists.listIds, ["phone:liked"])
        XCTAssertEqual(lists.collections.map(\.ids), [["two", "one"]])
        XCTAssertEqual(album.ready(in: ["one"]), ["one"])
        XCTAssertFalse(album.complete(in: ["one"]))
        XCTAssertTrue(album.complete(in: ["one", "two"]))
        let loaded = try JSONDecoder().decode(DownloadedLists.self, from: JSONEncoder().encode(lists))
        XCTAssertEqual(DownloadedLists().recovered(loaded), lists)
        lists.removeAll()
        XCTAssertTrue(lists.collections.isEmpty)
    }

    func testAlbumTagsAloneDoNotClaimCompleteness() {
        let files = ["one", "two"].map {
            SavedSong(videoId: $0, title: $0, artist: "Artist", album: "Record", duration: 190,
                      bytes: 1024, fileName: $0, savedAt: now)
        }
        var library = LocalLibrary()
        let id = library.createPlaylist(named: "Partial", items: [track, MediaItem(kind: .song, title: "Other", videoId: "three")], at: now)
        let groups = library.offlineGroups(files, collections: [], onRepeat: [])
        XCTAssertEqual(groups.map(\.kind), [.playlist, .album])
        XCTAssertEqual(groups.first?.id, LocalLibrary.phoneListId(id))
        XCTAssertTrue(groups.allSatisfy { !$0.complete(in: ["one", "two"]) })
    }
}
