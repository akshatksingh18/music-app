import Foundation
import XCTest
@testable import MusicCore

final class LocalLibraryTests: XCTestCase {
    private let start = Date(timeIntervalSince1970: 1_800_000_000)
    private func song(_ id: String, _ artist: String = "Mira Vale") -> MediaItem {
        MediaItem(kind: .song, title: "Song \(id)", artist: artist, videoId: id)
    }

    func testLikeTogglesAndNewestComesFirst() {
        var library = LocalLibrary()
        XCTAssertTrue(library.toggleLike(song("a")))
        XCTAssertTrue(library.toggleLike(song("b")))
        XCTAssertEqual(library.liked.map(\.videoId), ["b", "a"])
        XCTAssertTrue(library.isLiked("a"))
        XCTAssertFalse(library.toggleLike(song("a")))
        XCTAssertFalse(library.isLiked("a"))
        XCTAssertFalse(library.toggleLike(MediaItem(kind: .album, title: "No video")))
    }

    func testHistorySkipsRepeatsAndForgetsAfterNinetyDays() {
        var library = LocalLibrary()
        library.recordPlay(song("a"), at: start)
        library.recordPlay(song("a"), at: start.addingTimeInterval(30))
        XCTAssertEqual(library.history.count, 1, "the same song reported again is one play")
        library.recordPlay(song("a"), at: start.addingTimeInterval(300))
        XCTAssertEqual(library.history.count, 2, "played again later counts")
        library.recordPlay(song("b"), at: start.addingTimeInterval(91 * 86_400))
        XCTAssertEqual(library.history.map(\.item.videoId), ["b"])
    }

    func testTopArtistsCountPlays() {
        var library = LocalLibrary()
        for (offset, play) in [("a", "Lumen Coast"), ("b", "Mira Vale"), ("c", "Mira Vale"), ("d", "Northbound"), ("e", "")].enumerated() {
            library.recordPlay(song(play.0, play.1), at: start.addingTimeInterval(Double(offset) * 120))
        }
        let top = library.topArtists(limit: 2)
        XCTAssertEqual(top.map(\.name), ["Mira Vale", "Northbound"])
        XCTAssertEqual(top.first?.plays, 2)
    }

    func testRecentSearchesMoveToTheFrontAndStayShort() {
        var library = LocalLibrary()
        for index in 0..<12 { library.recordSearch("query \(index)") }
        library.recordSearch("QUERY 5")
        XCTAssertEqual(library.recentSearches.count, LocalLibrary.searchLimit)
        XCTAssertEqual(library.recentSearches.first, "QUERY 5")
        XCTAssertEqual(library.recentSearches.filter { $0.lowercased() == "query 5" }.count, 1)
    }

    func testOpenedResultsMoveToTheFrontOnceAndStayShort() throws {
        func song(_ index: Int) -> MediaItem { MediaItem(kind: .song, title: "Song \(index)", videoId: "v\(index)") }
        var library = LocalLibrary()
        for index in 0..<15 { library.recordFound(song(index)) }
        library.recordFound(song(9))
        library.recordFound(MediaItem(kind: .song, title: ""))
        XCTAssertEqual(library.recentFound.count, LocalLibrary.foundLimit)
        XCTAssertEqual(library.recentFound.prefix(2).map(\.title), ["Song 9", "Song 14"])
        library.forgetFound(song(9))
        XCTAssertEqual(library.recentFound.first?.title, "Song 14")
        XCTAssertEqual(try JSONDecoder().decode(LocalLibrary.self, from: JSONEncoder().encode(library)), library)
    }

    func testOneRecentSearchCanBeForgotten() {
        var library = LocalLibrary()
        library.recordSearch("Lo-fi")
        library.recordSearch("Jazz")
        library.forgetSearch(" lo-FI ")
        XCTAssertEqual(library.recentSearches, ["Jazz"])
        library.forgetSearch("Nothing like it")
        XCTAssertEqual(library.recentSearches, ["Jazz"])
    }

    func testPlaylistsAddRemoveRenameDelete() {
        var library = LocalLibrary()
        let id = library.createPlaylist(named: "  Late drives ", at: start)
        library.add(song("a"), toPlaylist: id, at: start)
        library.add(song("a"), toPlaylist: id, at: start)
        library.add(song("b"), toPlaylist: id, at: start)
        XCTAssertEqual(library.playlists[0].name, "Late drives")
        XCTAssertEqual(library.playlists[0].items.map(\.videoId), ["a", "b"])
        library.removeItems(at: IndexSet(integer: 0), fromPlaylist: id, at: start)
        XCTAssertEqual(library.playlists[0].items.map(\.videoId), ["b"])
        library.renamePlaylist(id, to: "Night")
        XCTAssertEqual(library.playlists[0].name, "Night")
        library.deletePlaylist(id)
        XCTAssertTrue(library.playlists.isEmpty)
    }

    func testUpNextPlaysQueuedSongsBeforeThePhoneList() {
        var upNext = UpNext()
        upNext.startContext([song("x"), song("y")], name: "Liked songs")
        XCTAssertEqual(upNext.next?.videoId, "x")
        upNext.add(song("a"))
        upNext.playNext(song("b"))
        XCTAssertEqual(upNext.queued.map(\.videoId), ["b", "a"])
        XCTAssertEqual(upNext.next?.videoId, "b")
        upNext.started("b")
        upNext.started("a")
        XCTAssertEqual(upNext.next?.videoId, "x")
        upNext.started("x")
        XCTAssertEqual(upNext.next?.videoId, "y")
        upNext.started("unrelated")
        XCTAssertEqual(upNext.next?.videoId, "y", "a song the page chose itself changes nothing")
        upNext.endContext()
        XCTAssertNil(upNext.next)
    }

    func testUpNextMovesLikeAList() {
        var upNext = UpNext()
        ["a", "b", "c", "d"].forEach { upNext.add(song($0)) }
        upNext.moveQueued(from: IndexSet(integer: 0), to: 3)
        XCTAssertEqual(upNext.queued.map(\.videoId), ["b", "c", "a", "d"])
        upNext.moveQueued(from: IndexSet(integer: 3), to: 0)
        XCTAssertEqual(upNext.queued.map(\.videoId), ["d", "b", "c", "a"])
        upNext.removeQueued(at: IndexSet([1, 2]))
        XCTAssertEqual(upNext.queued.map(\.videoId), ["d", "a"])
    }
}
