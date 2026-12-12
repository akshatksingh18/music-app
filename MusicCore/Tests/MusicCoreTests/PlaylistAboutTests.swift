import Foundation
import XCTest
@testable import MusicCore

/// A phone playlist's description: set, trimmed, removed, copied, shared, searched and read
/// from files saved before it existed.
final class PlaylistAboutTests: XCTestCase {
    private let date = Date(timeIntervalSince1970: 1_800_000_000)

    private func libraryWithPlaylist() -> (LocalLibrary, UUID) {
        var library = LocalLibrary()
        let playlist = LocalPlaylist(name: "Road", items: [MediaItem(kind: .song, title: "Song", artist: "Amy", videoId: "a")], updated: date)
        library.playlists = [playlist]
        return (library, playlist.id)
    }

    func testSetTrimsCutsAndRemoves() {
        var (library, id) = libraryWithPlaylist()
        library.setAbout("  Songs for long drives \n", ofPlaylist: id, at: date)
        XCTAssertEqual(library.playlists[0].about, "Songs for long drives")
        library.setAbout(String(repeating: "x", count: 400), ofPlaylist: id, at: date)
        XCTAssertEqual(library.playlists[0].about?.count, LocalLibrary.aboutLimit)
        library.setAbout("   ", ofPlaylist: id, at: date)
        XCTAssertNil(library.playlists[0].about)
    }

    func testDuplicateShareAndSearchUseIt() {
        var (library, id) = libraryWithPlaylist()
        library.setAbout("Night drives", ofPlaylist: id, at: date)
        let copy = library.duplicatePlaylist(id, at: date)
        XCTAssertEqual(library.playlists.first { $0.id == copy }?.about, "Night drives")
        XCTAssertEqual(LocalLibrary.shareText(name: "Road", about: "Night drives", items: library.playlists[0].items),
                       "Road (1 song)\nNight drives\n1. Song – Amy")
        XCTAssertEqual(library.search("night").playlists.count, 2)
    }

    func testOlderFilesReadWithoutIt() throws {
        let json = #"{"id":"6F9619FF-8B86-D011-B42D-00C04FC964FF","name":"Old","items":[]}"#
        let playlist = try JSONDecoder().decode(LocalPlaylist.self, from: Data(json.utf8))
        XCTAssertNil(playlist.about)
    }
}
