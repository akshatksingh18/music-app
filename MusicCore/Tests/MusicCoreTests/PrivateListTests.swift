import Foundation
import XCTest
@testable import MusicCore

/// A phone playlist whose plays stay private: only its own songs, only while it is on, and read
/// from files saved before the switch existed.
final class PrivateListTests: XCTestCase {
    private let date = Date(timeIntervalSince1970: 1_800_000_000)
    private let song = MediaItem(kind: .song, title: "Rain", artist: "Amy", videoId: "a")
    private let other = MediaItem(kind: .song, title: "Sun", artist: "Bea", videoId: "b")

    private func libraryWithPlaylist() -> (LocalLibrary, UUID) {
        var library = LocalLibrary()
        let playlist = LocalPlaylist(name: "Sleep", items: [song], updated: date)
        library.playlists = [playlist]
        return (library, playlist.id)
    }

    func testOnlyItsOwnSongsWhileOn() {
        var (library, id) = libraryWithPlaylist()
        let listId = LocalLibrary.phoneListId(id)
        XCTAssertFalse(library.keepsPlayPrivate(song, inList: listId), "off by default")
        library.setPlaysPrivate(true, ofPlaylist: id)
        XCTAssertTrue(library.keepsPlayPrivate(song, inList: listId))
        XCTAssertFalse(library.keepsPlayPrivate(other, inList: listId), "a radio song after the list counts")
        XCTAssertFalse(library.keepsPlayPrivate(song, inList: nil), "played from elsewhere")
        XCTAssertFalse(library.keepsPlayPrivate(song, inList: LocalLibrary.phoneListId(UUID())))
        library.setPlaysPrivate(false, ofPlaylist: id)
        XCTAssertFalse(library.keepsPlayPrivate(song, inList: listId))
    }

    func testLikedSongsGoToCollectingPlaylists() throws {
        var (library, id) = libraryWithPlaylist()
        let gym = LocalPlaylist(name: "Gym", updated: date)
        library.playlists.append(gym)
        XCTAssertEqual(library.collectLikes([other], at: date), [], "no playlist collects by default")
        library.setCollectsLikes(true, ofPlaylist: id)
        library.setCollectsLikes(true, ofPlaylist: gym.id)
        XCTAssertEqual(library.collectLikes([song, other], at: date), ["Sleep", "Gym"])
        XCTAssertEqual(library.playlists[0].items.compactMap { $0.videoId }, ["a", "b"], "a song already in it stays once")
        XCTAssertEqual(library.playlists[1].items.compactMap { $0.videoId }, ["a", "b"])
        XCTAssertEqual(library.collectLikes([song], at: date), [], "nothing new")
        library.setCollectsLikes(false, ofPlaylist: gym.id)
        let saved = try JSONDecoder().decode(LocalLibrary.self, from: JSONEncoder().encode(library))
        XCTAssertEqual(saved.playlists.map { $0.collectsLikes }, [true, false], "kept in the library file")
    }

    func testDuplicateKeepsTheSwitches() throws {
        var (library, id) = libraryWithPlaylist()
        library.setPlaysPrivate(true, ofPlaylist: id)
        library.setAddsToTop(true, ofPlaylist: id)
        let copyId = try XCTUnwrap(library.duplicatePlaylist(id, at: date))
        let copy = try XCTUnwrap(library.playlists.first { $0.id == copyId })
        XCTAssertTrue(copy.playsPrivate)
        XCTAssertTrue(copy.addsToTop)
        XCTAssertTrue(library.keepsPlayPrivate(song, inList: LocalLibrary.phoneListId(copyId)))
    }

    func testOlderFilesDecodeWithItOff() throws {
        var (library, id) = libraryWithPlaylist()
        library.setPlaysPrivate(true, ofPlaylist: id)
        let data = try JSONEncoder().encode(library.playlists[0])
        XCTAssertTrue(try JSONDecoder().decode(LocalPlaylist.self, from: data).playsPrivate)
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        object.removeValue(forKey: "playsPrivate")
        let old = try JSONSerialization.data(withJSONObject: object)
        XCTAssertFalse(try JSONDecoder().decode(LocalPlaylist.self, from: old).playsPrivate)
    }
}
