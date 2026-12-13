import XCTest
@testable import MusicCore

/// Home's hidden sections: stored in order, shown again, unknown names ignored.
final class HomeSectionTests: XCTestCase {
    func testHideShowAndRead() {
        var stored = ""
        stored = HomeSection.storing(.yourPlaylists, shown: false, in: stored)
        stored = HomeSection.storing(.jumpBackIn, shown: false, in: stored)
        stored = HomeSection.storing(.jumpBackIn, shown: false, in: stored)
        XCTAssertEqual(stored, "jumpBackIn,yourPlaylists")
        XCTAssertEqual(HomeSection.hidden(in: stored), [.jumpBackIn, .yourPlaylists])
        stored = HomeSection.storing(.jumpBackIn, shown: true, in: stored)
        XCTAssertEqual(stored, "yourPlaylists")
        XCTAssertEqual(HomeSection.hidden(in: "madeForYou,someLaterSection,"), [.madeForYou])
        XCTAssertTrue(HomeSection.hidden(in: "").isEmpty)
        stored = HomeSection.storing(.listenLater, shown: false, in: "recentlyPlayed,jumpBackIn")
        XCTAssertEqual(stored, "jumpBackIn,listenLater,recentlyPlayed", "Listen later sits after Jump back in")
        XCTAssertEqual(HomeSection.listenLater.title, "Listen later")
    }

    func testHomeSectionsKeepAChosenOrder() {
        XCTAssertEqual(HomeSection.ordered(in: ""), Array(HomeSection.allCases))
        let order = HomeSection.ordered(in: "madeForYou,someLaterSection,yourWeek,madeForYou")
        XCTAssertEqual(Array(order.prefix(3)), [.madeForYou, .yourWeek, .jumpBackIn])
        XCTAssertEqual(order.count, HomeSection.allCases.count)
        XCTAssertEqual(Set(order), Set(HomeSection.allCases))
        let stored = HomeSection.storing(order: order)
        XCTAssertTrue(stored.hasPrefix("madeForYou,yourWeek,jumpBackIn,"))
        XCTAssertEqual(HomeSection.ordered(in: stored), order)
        XCTAssertEqual(HomeSection.storing(order: Array(HomeSection.allCases)), "")
    }

    /// Settings → Library's rows use the same stored list as Home's sections.
    func testLibraryShortcutsHideInTheirOwnOrder() {
        var stored = LibraryShortcut.storing(.bookmarks, shown: false, in: "")
        stored = LibraryShortcut.storing(.downloads, shown: false, in: stored)
        XCTAssertEqual(stored, "downloads,bookmarks")
        XCTAssertEqual(LibraryShortcut.hidden(in: stored + ",jumpBackIn"), [.downloads, .bookmarks])
        XCTAssertEqual(LibraryShortcut.storing(.downloads, shown: true, in: stored), "bookmarks")
        XCTAssertEqual(LibraryShortcut.allCases.map(\.title), ["Downloads", "Your stats", "Listen later", "Bookmarks"])
    }

    /// Jump back in: a removed list leaves, Undo puts it back at its place, and Undo after the
    /// list was played again keeps it once.
    func testRemovingFromJumpBackIn() throws {
        let album = MediaItem(kind: .album, title: "Blue", artist: "Amy", browseId: "MPREb_1")
        let mix = MediaItem(kind: .playlist, title: "Mix", artist: "", browseId: "VLRD1")
        let other = MediaItem(kind: .album, title: "Red", artist: "Bea", browseId: "MPREb_2")
        var library = LocalLibrary()
        for item in [other, mix, album] { library.noteList(item) }
        XCTAssertEqual(library.jumpBackIn.map { $0.title }, ["Blue", "Mix", "Red"])
        let index = try XCTUnwrap(library.forgetList(mix))
        XCTAssertEqual(index, 1)
        XCTAssertEqual(library.jumpBackIn.map { $0.title }, ["Blue", "Red"])
        XCTAssertNil(library.forgetList(mix), "already gone")
        library.restoreList(mix, at: index)
        XCTAssertEqual(library.jumpBackIn.map { $0.title }, ["Blue", "Mix", "Red"])
        library.forgetList(mix)
        library.noteList(mix)
        library.restoreList(mix, at: index)
        XCTAssertEqual(library.jumpBackIn.map { $0.title }, ["Mix", "Blue", "Red"], "played again: kept once")
    }
}
