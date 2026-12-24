import Foundation
import XCTest
@testable import MusicCore

/// Removing duplicates from a phone list and sharing it as text (synthetic songs).
final class ListToolsTests: XCTestCase {
    private func song(_ id: String, _ title: String, _ artist: String) -> MediaItem {
        MediaItem(kind: .song, title: title, artist: artist, videoId: id)
    }

    func testLaterCopiesByIdOrTitleAndMainArtist() {
        let items = [
            song("a", "Halo", "Beyoncé"),
            song("b", "halo", "Beyonce"),            // same song, another ID
            song("c", "Halo", "Beyoncé & Jay-Z"),    // same main artist
            song("a", "Halo", "Beyoncé"),            // same ID
            song("d", "Halo", "Florence + the Machine"),
            song("e", "Halo (Remix)", "Beyoncé"),
        ]
        XCTAssertEqual(Array(LocalLibrary.duplicateOffsets(items)), [1, 2, 3])
        XCTAssertTrue(LocalLibrary.duplicateOffsets([]).isEmpty)
    }

    /// Apple Music's Add Playlist Songs: adding to a playlist likes the songs not liked yet, once
    /// each, never an album; switched off, likes stay as they were.
    func testAddingToAPlaylistCanLikeTheSongs() {
        var library = LocalLibrary()
        let id = library.createPlaylist(named: "Run", at: Date(timeIntervalSince1970: 1))
        library.like([song("a", "A", "X")])
        let album = MediaItem(kind: .album, title: "LP", browseId: "MPREb_1")
        let items = [song("a", "A", "X"), song("b", "B", "Y"), song("b", "B", "Y"), album, song("c", "C", "Z")]
        let first = library.add(Array(items.prefix(3)), toPlaylist: id, at: Date(), liking: false)
        XCTAssertEqual(first.added, 2)
        XCTAssertTrue(first.liked.isEmpty)
        XCTAssertEqual(library.liked.compactMap { $0.videoId }, ["a"])
        let second = library.add(items, toPlaylist: id, at: Date(), liking: true)
        XCTAssertEqual(second.added, 1)
        XCTAssertEqual(second.liked.compactMap { $0.videoId }, ["b", "c"])
        XCTAssertEqual(library.liked.compactMap { $0.videoId }, ["b", "c", "a"])
        XCTAssertTrue(library.add(items, toPlaylist: UUID(), at: Date(), liking: true).liked.isEmpty)
    }

    /// Spotify's playlist bulk edit: picked songs move to the top or bottom in their order.
    func testPickedSongsMoveToTheTopOrBottom() {
        var library = LocalLibrary()
        let id = library.createPlaylist(named: "Run", at: Date(timeIntervalSince1970: 1))
        library.add(["a", "b", "c", "d", "e"].map { song($0, $0, "X") }, toPlaylist: id, at: Date())
        let order = { library.playlists[0].items.compactMap { $0.videoId } }
        XCTAssertTrue(library.movePicked([1, 3], inPlaylist: id, toTop: true))
        XCTAssertEqual(order(), ["b", "d", "a", "c", "e"])
        XCTAssertTrue(library.movePicked([0, 2], inPlaylist: id, toTop: false))
        XCTAssertEqual(order(), ["d", "c", "e", "b", "a"])
        XCTAssertFalse(library.movePicked([3, 4], inPlaylist: id, toTop: false), "Already at the bottom")
        XCTAssertFalse(library.movePicked([], inPlaylist: id, toTop: true))
        XCTAssertFalse(library.movePicked([9], inPlaylist: id, toTop: true))
        XCTAssertFalse(library.movePicked([0], inPlaylist: UUID(), toTop: true))
    }

    func testShareTextListsTheSongsInOrder() {
        let text = LocalLibrary.shareText(name: "Road trip", items: [
            song("a", "Halo", "Beyoncé"),
            MediaItem(kind: .album, title: "Not a song", browseId: "MPRE1"),
            MediaItem(kind: .song, title: "Untitled", videoId: "b"),
        ])
        XCTAssertEqual(text, "Road trip (2 songs)\n1. Halo – Beyoncé\n2. Untitled")
    }
}

/// Library's playlist sort.
final class PlaylistOrderTests: XCTestCase {
    func testPinnedFirstThenEachOrder() {
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        var library = LocalLibrary()
        let a = LocalPlaylist(name: "banana", updated: start)
        let b = LocalPlaylist(name: "Apple", updated: start.addingTimeInterval(20))
        let c = LocalPlaylist(name: "cherry", updated: start.addingTimeInterval(10), pinned: true)
        library.playlists = [a, b, c]
        library.recentLists = [MediaItem(kind: .playlist, title: "Apple", browseId: LocalLibrary.phoneListId(b.id))]
        XCTAssertEqual(library.orderedPlaylists(by: .custom).map(\.name), ["cherry", "banana", "Apple"])
        XCTAssertEqual(library.orderedPlaylists(by: .name).map(\.name), ["cherry", "Apple", "banana"])
        XCTAssertEqual(library.orderedPlaylists(by: .updated).map(\.name), ["cherry", "Apple", "banana"])
        XCTAssertEqual(library.orderedPlaylists(by: .played).map(\.name), ["cherry", "Apple", "banana"])
    }
}

/// A phone playlist's own cover photo.
final class PlaylistCoverTests: XCTestCase {
    func testSetRemoveAndReadOlderFiles() throws {
        var library = LocalLibrary()
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        let id = library.createPlaylist(named: "Road trip", at: start)
        library.setCover(Data([1, 2, 3]), ofPlaylist: id, at: start.addingTimeInterval(5))
        XCTAssertEqual(library.playlists.first?.cover, Data([1, 2, 3]))
        XCTAssertEqual(library.playlists.first?.updated, start.addingTimeInterval(5))
        let copy = try JSONDecoder().decode(LocalLibrary.self, from: JSONEncoder().encode(library))
        XCTAssertEqual(copy.playlists.first?.cover, Data([1, 2, 3]), "the cover is kept in the library file and backups")
        library.setCover(nil, ofPlaylist: id, at: start)
        XCTAssertNil(library.playlists.first?.cover)
        let old = #"{"id":"\#(id.uuidString)","name":"Old","items":[]}"#
        XCTAssertNil(try JSONDecoder().decode(LocalPlaylist.self, from: Data(old.utf8)).cover)
    }
}

final class LengthSummaryTests: XCTestCase {
    func testLengthSummary() {
        let songs = [MediaItem(kind: .song, title: "A", videoId: "a", duration: 2_400),
                     MediaItem(kind: .song, title: "B", videoId: "b", duration: 1_500),
                     MediaItem(kind: .song, title: "C", videoId: "c")]
        XCTAssertEqual(songs.lengthSummary, "3 songs • 1 h 5 min+", "one length is not known")
        XCTAssertEqual(Array(songs.prefix(2)).lengthSummary, "2 songs • 1 h 5 min")
        XCTAssertEqual(Array(songs.suffix(1)).lengthSummary, "1 song", "never 0 min")
        XCTAssertEqual([MediaItem]().lengthSummary, "0 songs")
        XCTAssertEqual(Array(songs.prefix(1)).lengthSummary, "1 song • 40 min")
    }

    func testEndTime() {
        let now = Date(timeIntervalSince1970: 1_000_000)
        let songs = [MediaItem(kind: .song, title: "A", videoId: "a", duration: 200),
                     MediaItem(kind: .song, title: "B", videoId: "b")]
        XCTAssertEqual(Array(songs.prefix(1)).endTime(leftOfSong: 100, now: now), now.addingTimeInterval(300))
        XCTAssertNil(songs.endTime(leftOfSong: 100, now: now), "a length that is not known gives no time")
        XCTAssertEqual([MediaItem]().endTime(leftOfSong: -5, now: now), nil, "nothing left")
        XCTAssertEqual([MediaItem]().endTime(leftOfSong: 60, now: now), now.addingTimeInterval(60))
    }
}
