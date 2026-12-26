import Foundation
import XCTest
@testable import MusicCore

/// Library folders, pins, album sorting, the library search and picking songs in the queue.
final class LibraryOrganizeTests: XCTestCase {
    private func song(_ id: String, _ title: String, artist: String = "Test Artist", album: String = "") -> MediaItem {
        MediaItem(kind: .song, title: title, artist: artist, album: album, videoId: id)
    }

    private func album(_ id: String, _ title: String, subtitle: String) -> MediaItem {
        MediaItem(kind: .album, title: title, subtitle: subtitle, browseId: id)
    }

    func testFoldersHoldPlaylistsAndRemovingOneKeepsThem() throws {
        var library = LocalLibrary()
        let date = Date(timeIntervalSince1970: 1)
        library.playlists = [LocalPlaylist(name: "Run", updated: date), LocalPlaylist(name: "Gym", updated: date),
                             LocalPlaylist(name: "Sleep", updated: date)]
        let (run, gym, sleep) = (library.playlists[0].id, library.playlists[1].id, library.playlists[2].id)
        library.move(playlist: run, toFolder: " Workout ")
        library.move(playlist: gym, toFolder: "Workout")
        library.move(playlist: sleep, toFolder: "Calm")
        XCTAssertEqual(library.folders, ["Calm", "Workout"], "A to Z, trimmed, each once")

        library.renameFolder("Calm", to: "Workout")
        XCTAssertEqual(library.folders, ["Workout"], "renaming onto a name in use merges")
        library.move(playlist: sleep, toFolder: "  ")
        XCTAssertNil(library.playlists[2].folder, "a blank name takes it out")

        let copy = try XCTUnwrap(library.duplicatePlaylist(run, at: date))
        XCTAssertEqual(library.playlists.first { $0.id == copy }?.folder, "Workout", "a copy stays in the folder")

        library.removeFolder("Workout")
        XCTAssertTrue(library.folders.isEmpty)
        XCTAssertEqual(library.playlists.count, 4, "removing a folder keeps its playlists")

        // Files saved before folders existed still load.
        let old = #"{"id":"6F9619FF-8B86-D011-B42D-00CF4FC964FF","name":"Old","items":[]}"#
        XCTAssertNil(try JSONDecoder().decode(LocalPlaylist.self, from: Data(old.utf8)).folder)
    }

    /// Playing a folder: its playlists' songs in your order, each once, none from a private
    /// playlist or another folder.
    func testFolderSongsPlayAsOneList() {
        var library = LocalLibrary()
        let date = Date(timeIntervalSince1970: 1)
        library.playlists = [
            LocalPlaylist(name: "Run", items: [song("a", "A"), song("b", "B")], updated: date),
            LocalPlaylist(name: "Gym", items: [song("b", "B"), song("c", "C"), album("MPREb_x", "X", subtitle: "")], updated: date),
            LocalPlaylist(name: "Night", items: [song("d", "D")], updated: date),
            LocalPlaylist(name: "Other", items: [song("e", "E")], updated: date),
        ]
        for index in 0..<3 { library.move(playlist: library.playlists[index].id, toFolder: "Workout") }
        library.setPlaysPrivate(true, ofPlaylist: library.playlists[2].id)
        XCTAssertEqual(library.songs(inFolder: "Workout").compactMap { $0.videoId }, ["a", "b", "c"])
        XCTAssertTrue(library.songs(inFolder: "Nothing").isEmpty)
    }

    func testPinsAtMostTheLimitAndNoSongs() {
        var library = LocalLibrary()
        library.togglePinned(song("s1", "A song"))
        XCTAssertTrue(library.pins.isEmpty, "songs are not pinned")
        for index in 1...(LocalLibrary.pinLimit + 1) { library.togglePinned(album("MPREb_\(index)", "Album \(index)", subtitle: "")) }
        XCTAssertEqual(library.pins.count, LocalLibrary.pinLimit)
        XCTAssertFalse(library.canPin)
        XCTAssertTrue(library.isPinned(album("MPREb_3", "Renamed", subtitle: "")), "matched by page")
        library.togglePinned(album("MPREb_3", "Album 3", subtitle: ""))
        XCTAssertFalse(library.isPinned(album("MPREb_3", "Album 3", subtitle: "")))
        XCTAssertTrue(library.canPin)

        var other = LocalLibrary()
        other.pins = [album("MPREb_99", "Album 99", subtitle: ""), album("MPREb_1", "Album 1", subtitle: "")]
        _ = library.merge(other, now: Date())
        XCTAssertEqual(library.pins.count, LocalLibrary.pinLimit, "a restore adds new pins only, up to the limit")
    }

    func testAlbumsSortByTitleOrArtist() {
        let albums = [album("a", "Zeta", subtitle: "Album • Band B • 2024"),
                      album("b", "alpha", subtitle: "EP • Band A • 2023"),
                      album("c", "Beta", subtitle: "Album • Band B • 2022")]
        XCTAssertEqual(AlbumOrder.saved.sorted(albums).map(\.title), ["Zeta", "alpha", "Beta"])
        XCTAssertEqual(AlbumOrder.title.sorted(albums).map(\.title), ["alpha", "Beta", "Zeta"])
        XCTAssertEqual(AlbumOrder.artist.sorted(albums).map(\.title), ["alpha", "Beta", "Zeta"],
                       "Band A, then Band B's albums by title")
    }

    func testLibrarySortsByRecentsNameOrCreatorWithPinsFirst() {
        let items = [album("a", "Zeta", subtitle: "Album • Band B • 2024"), album("phone:1", "Running", subtitle: "Your playlist"),
                     MediaItem(kind: .artist, title: "Band A", browseId: "b"), album("c", "Beta", subtitle: "Playlist • Band B • 20 songs"),
                     album("phone:2", "Pinned", subtitle: "Your playlist")]
        func titles(_ order: LibraryOrder) -> [String] {
            order.sorted(items, pinned: ["phone:2"], rank: ["c": 0, "a": 1, "b": 2, "phone:1": 3]).map(\.title)
        }
        XCTAssertEqual(titles(.recents), ["Pinned", "Beta", "Zeta", "Band A", "Running"])
        XCTAssertEqual(titles(.name), ["Pinned", "Band A", "Beta", "Running", "Zeta"])
        XCTAssertEqual(titles(.creator), ["Pinned", "Running", "Band A", "Beta", "Zeta"], "yours, then by whose it is")
    }

    func testSearchFindsSongsPlaylistsAndListsOnce() {
        var library = LocalLibrary()
        let shared = song("v1", "Night Drive", album: "Roads")
        library.liked = [shared, song("v3", "Drive Hidden")]
        library.playlists = [LocalPlaylist(name: "Drive home", items: [shared, song("v2", "Morning")], updated: Date())]
        library.playlists[0].folder = "Car"
        library.hidden = [song("v3", "Drive Hidden")]
        library.saved = [album("MPREb_x", "Drive Album", subtitle: "Album • Test Artist")]
        library.pins = library.saved
        let downloads = [song("v4", "Long Drive")]

        let results = library.search("drive", downloads: downloads)
        XCTAssertEqual(results.songs.map(\.videoId), ["v1", "v4"], "each once, hidden songs left out")
        XCTAssertEqual(results.playlists.map(\.name), ["Drive home"])
        XCTAssertEqual(results.lists.map(\.title), ["Drive Album"], "pinned and saved shows once")
        XCTAssertEqual(library.search("car").playlists.map(\.name), ["Drive home"], "by folder name")
        XCTAssertEqual(library.search("roads").songs.map(\.videoId), ["v1"], "by album")
        XCTAssertTrue(library.search("  ").isEmpty)
    }

    func testPickedQueueSongsMoveToTheFrontInOrder() {
        var upNext = UpNext()
        _ = upNext.add(["a", "b", "c", "d"].map { song($0, $0) })
        upNext.moveQueuedToFront(IndexSet([3, 1, 9]))
        XCTAssertEqual(upNext.queued.compactMap(\.videoId), ["b", "d", "a", "c"])
    }

    func testEditPinsReordersAndUnpins() {
        var library = LocalLibrary()
        for index in 1...4 { library.togglePinned(album("MPREb_\(index)", "Album \(index)", subtitle: "")) }
        library.movePins(from: IndexSet(integer: 0), to: 3)
        XCTAssertEqual(library.pins.map(\.title), ["Album 2", "Album 3", "Album 1", "Album 4"])
        library.movePins(from: IndexSet([2, 3]), to: 0)
        XCTAssertEqual(library.pins.map(\.title), ["Album 1", "Album 4", "Album 2", "Album 3"])
        library.unpin(at: IndexSet([0, 2]))
        XCTAssertEqual(library.pins.map(\.title), ["Album 4", "Album 3"])
    }
}

