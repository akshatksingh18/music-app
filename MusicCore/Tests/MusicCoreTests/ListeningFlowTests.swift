import Foundation
import XCTest
@testable import MusicCore

final class ListeningFlowTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 5_000_000)
    private let track = MediaItem(kind: .song, title: "Blue Hour", videoId: "one")
    private let second = MediaItem(kind: .song, title: "Blue Hour", videoId: "two")

    func testShortcutsNeedAnExplicitNameAndNeverReplaceMusicMatches() {
        for link in ListeningShortcut.allCases {
            XCTAssertEqual(ListeningShortcut.match(link.rawValue.uppercased()), link)
        }
        XCTAssertEqual(ListeningShortcut.match("  offline "), .offline)
        XCTAssertEqual(ListeningShortcut.match("backup"), .backup)
        XCTAssertEqual(ListeningShortcut.match("stats"), .stats)
        XCTAssertNil(ListeningShortcut.match("Private Dancer"))
        XCTAssertNil(ListeningShortcut.match("lyrics for"))
        XCTAssertNil(ListeningShortcut.match(""))
    }

    func testSettingsSearchFindsControlsAndPreservesSpecificDestinations() {
        func matches(_ query: String) -> [SettingsTopic] {
            SettingsTopic.allCases.filter { $0.matches(query) }
        }
        XCTAssertEqual(matches("HEADPHONES"), [.playback])
        XCTAssertEqual(matches("mobile data"), [.storage])
        XCTAssertEqual(matches("sleep timer"), [.playback])
        XCTAssertEqual(matches("backup"), [.backup])
        XCTAssertEqual(matches("Back up to Files"), [.backup])
        XCTAssertEqual(matches("Time-synced lyrics from LRCLIB"), [.lyrics])
        XCTAssertEqual(matches("Private session"), [.privacy])
        XCTAssertEqual(matches("Offline mode"), [.offline])
        XCTAssertEqual(matches("lyrics"), [.lyrics])
        XCTAssertEqual(matches("Tests and log"), [.diagnostics])
        XCTAssertEqual(matches("clear history"), [.history])
        XCTAssertTrue(SettingsTopic.playback.includes(.headphones, query: "bluetooth"))
        XCTAssertFalse(SettingsTopic.playback.includes(.ads, query: "bluetooth"))
        XCTAssertTrue(SettingsTopic.storage.includes(.cellular, query: "wifi"))
        XCTAssertFalse(SettingsTopic.storage.includes(.files, query: "wifi"))
        XCTAssertFalse(SettingsTopic.history.includes(.plays, query: "remember searches"))
        XCTAssertTrue(SettingsTopic.playback.includes(.longMixes, query: ""))
        XCTAssertTrue(matches("...").isEmpty)
        for section in HomeSection.allCases { XCTAssertTrue(SettingsTopic.home.matches(section.title)) }
        for link in LibraryShortcut.allCases { XCTAssertTrue(SettingsTopic.library.matches(link.title)) }
    }

    func testMixesMoveUpOnlyInTheDefaultOrder() {
        let order = HomeSection.ordered(in: "")
        XCTAssertEqual(Array(order.prefix(3)), [.jumpBackIn, .madeForYou, .speedDial])
        let custom = [HomeSection.speedDial, .yourMonth, .madeForYou]
        XCTAssertEqual(Array(HomeSection.ordered(in: HomeSection.storing(order: custom)).prefix(3)), custom)
    }

    func testQueueJumpAndResumeKeepPrivateDownloadedSourceAndRepeatOrder() throws {
        var library = LocalLibrary()
        let id = library.createPlaylist(named: "Private", items: [track, second], at: now)
        library.playlists[0].playsPrivate = true
        let source = LocalLibrary.phoneListId(id)
        var queue = UpNext()
        queue.startContext([second], name: "Private", first: track, sourceID: source, usesSavedFiles: true)
        queue.nowPlaying(track)
        XCTAssertNil(queue.jump(to: 0, expecting: track.id))
        XCTAssertEqual(queue.jump(to: 0, expecting: second.id), second)
        queue.nowPlaying(second)
        let data = try JSONEncoder().encode(queue)
        let saved = try JSONDecoder().decode(UpNext.self, from: data)
        var resumed = UpNext()
        XCTAssertTrue(resumed.restore(saved, resuming: second.id))
        XCTAssertEqual(resumed.previous, [track])
        XCTAssertTrue(resumed.usesSavedFiles)
        XCTAssertTrue(library.keepsPlayPrivate(second, inList: resumed.sourceID))
        XCTAssertTrue(resumed.loopIfFinished())
        XCTAssertEqual(resumed.context, [track, second])
        resumed.endContext()
        XCTAssertFalse(resumed.usesSavedFiles)
        XCTAssertNil(resumed.sourceID)
    }

    func testOlderDownloadsQueueAndSameNamedPlaylistAreDistinct() throws {
        let legacy = Data(#"{"contextName":"Downloads"}"#.utf8)
        var queue = try JSONDecoder().decode(UpNext.self, from: legacy)
        XCTAssertTrue(queue.usesSavedFiles)
        queue.startContext([second], name: "Downloads", first: track)
        let data = try JSONEncoder().encode(queue)
        XCTAssertFalse(try JSONDecoder().decode(UpNext.self, from: data).usesSavedFiles)
    }

    func testQueueTapKeepsDuplicatesAndRejectsStalePositions() {
        var queue = UpNext()
        queue.add([track, second, track])
        queue.moveQueued(from: IndexSet(integer: 3), to: 0)
        XCTAssertNil(queue.takeQueued(at: 1, expecting: track.id))
        XCTAssertEqual(queue.takeQueued(at: 2, expecting: track.id), track)
        XCTAssertEqual(queue.queued, [track, second])
        XCTAssertNil(queue.takeQueued(at: 2, expecting: track.id))
    }

    func testVideoFilterAndDuplicateSuggestions() {
        let video = MediaItem(kind: .video, title: track.title, videoId: "live")
        var library = LocalLibrary()
        library.liked = [video, track, second]
        let matches = library.search(track.title)
        XCTAssertEqual(matches.matching(.songs, offline: false, downloaded: []).songs, [track, second])
        XCTAssertEqual(matches.matching(.videos, offline: true, downloaded: [video.id]).songs, [video])
        XCTAssertEqual(SearchResults.unique([track, video, video, second], excluding: [track.id]), [video, second])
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

    func testLoadingFirstPageDoesNotEraseTheRestOfADownloadedPlaylist() {
        let start = OfflineGroup(id: "list", title: "A", kind: .playlist, ids: ["one"], completeList: false)
        let full = OfflineGroup(id: "list", title: "A", kind: .playlist, ids: ["one", "two"])
        var lists = DownloadedLists()
        lists.remember(start)
        XCTAssertFalse(start.complete(in: ["one"]))
        lists.remember(full)
        lists.remember(start)
        XCTAssertEqual(lists.collections, [full])
        XCTAssertFalse(lists.collections[0].complete(in: ["one"]))
        XCTAssertTrue(lists.collections[0].complete(in: ["one", "two"]))
    }

    func testOfflineCheckUsesSavedDurationAndDistinctPlayableIDs() {
        let file = SavedSong(videoId: track.id, title: track.title, artist: "", duration: 197,
                             bytes: 20, fileName: "song", savedAt: now)
        let unrelated = MediaItem(kind: .album, title: "Album", videoId: "album")
        let unknown = MediaItem(kind: .song, title: "No ID")
        let check = OfflineCheck(tracks: [track, second, track, unrelated, unknown, second],
                                 library: OfflineLibrary(songs: [file]), queue: DownloadQueue())
        XCTAssertEqual(check.total, 2)
        XCTAssertEqual(check.ready, 1)
        XCTAssertEqual(check.seconds, 197)
        XCTAssertEqual(check.missing, [second])
        XCTAssertEqual(check.toDownload, [second])
    }

    func testOfflineCheckSkipsExistingQueueAndCancelsOnlyNewRequests() {
        var queue = DownloadQueue(saved: [second])
        let list = [track, second]
        let first = OfflineCheck(tracks: list, library: OfflineLibrary(), queue: queue)
        XCTAssertEqual(first.toDownload, [track])
        let submitted = Set(queue.add(first.toDownload).map(\.id))
        let waiting = OfflineCheck(tracks: list, library: OfflineLibrary(), queue: queue)
        XCTAssertEqual(waiting.ready, 0)
        XCTAssertEqual(waiting.missing, list)
        XCTAssertEqual(waiting.toDownload, [])
        let cancel = waiting.cancellable(from: submitted)
        XCTAssertEqual(cancel, [track])
        _ = queue.cancel(Set(cancel.map(\.id)))
        XCTAssertEqual(queue.saved, [second])
    }

    func testOfflineCheckDoesNotGuessAnUnknownLength() {
        let file = SavedSong(videoId: second.id, title: second.title, artist: "", duration: 0,
                             bytes: 20, fileName: "song", savedAt: now)
        let check = OfflineCheck(tracks: [second], library: OfflineLibrary(songs: [file]), queue: DownloadQueue())
        XCTAssertEqual(check.unknownDurations, 1)
        XCTAssertEqual(check.ready, 1)
        XCTAssertTrue(check.missing.isEmpty)
        XCTAssertTrue(check.toDownload.isEmpty)
    }
}
