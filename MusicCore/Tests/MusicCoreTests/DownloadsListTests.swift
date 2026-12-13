import Foundation
import MusicCore
import XCTest

/// The downloads list drops a damaged song alone, files no song owns are found, and so are
/// songs whose artwork copy is missing.
final class DownloadsListTests: XCTestCase {
    private func song(_ id: String) -> SavedSong {
        SavedSong(videoId: id, title: id, artist: "Amy", duration: 200, bytes: 1_000,
                  fileName: "\(id).caf", savedAt: Date(timeIntervalSince1970: 1_000))
    }

    func testADamagedSongDropsAlone() throws {
        let library = OfflineLibrary(songs: [song("a"), song("b"), song("c")])
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(library)) as? [String: Any])
        var songs = try XCTUnwrap(object["songs"] as? [Any])
        songs[1] = ["videoId": 7]
        songs.append(NSNull())
        object["songs"] = songs
        let data = try JSONSerialization.data(withJSONObject: object)
        let read = try JSONDecoder().decode(OfflineLibrary.self, from: data)
        XCTAssertEqual(read.songs.map(\.videoId), ["a", "c"])
        XCTAssertEqual(try JSONDecoder().decode(OfflineLibrary.self, from: Data("{}".utf8)).songs, [])
        XCTAssertEqual(try JSONDecoder().decode(OfflineLibrary.self, from: JSONEncoder().encode(library)), library)
    }

    func testStrayFilesAreThoseNoSongOwns() {
        let library = OfflineLibrary(songs: [song("a"), song("b")])
        let names = ["a.caf", "a.jpg", "a.lyrics.json", "b.caf", "c.caf", "c.jpg", "d.lyrics.json", ".hidden"]
        XCTAssertEqual(library.strayFiles(names), ["c.caf", "c.jpg", "d.lyrics.json"])
        XCTAssertEqual(OfflineLibrary().strayFiles(["x.caf"]), ["x.caf"])
    }

    func testDownloadsWhoseListWentMissingAreNeverDeleted() {
        let folder = ["a.caf", "a.jpg", "b.caf", "c.caf", "d.caf", "e.caf", "e.lyrics.json"]
        XCTAssertEqual(OfflineLibrary().strayFiles(folder, listRead: false), [], "a list not read deletes nothing")
        XCTAssertEqual(OfflineLibrary().strayFiles(folder), [], "five songs' audio at once is a lost list, kept")
        let mostly = OfflineLibrary(songs: [song("a"), song("b"), song("c")])
        XCTAssertEqual(mostly.strayFiles(folder), ["d.caf", "e.caf", "e.lyrics.json"], "a few leftovers still go")
    }

    func testAListReadLateKeepsItsSongsAndTheNewerOnes() {
        var meanwhile = OfflineLibrary(songs: [song("new")])
        var later = song("a")
        later.lastPlayedAt = Date(timeIntervalSince1970: 9_000)
        meanwhile.add(later)
        let saved = OfflineLibrary(songs: [song("a"), song("b")])
        let recovered = meanwhile.recovered(saved)
        XCTAssertEqual(Set(recovered.songs.map(\.videoId)), ["a", "b", "new"])
        XCTAssertEqual(recovered.song("a")?.lastPlayedAt, Date(timeIntervalSince1970: 9_000))
        XCTAssertEqual(recovered.songs.count, 3)
    }

    func testMissingArtworkIsFetchedOnlyWhenItsAddressIsKnown() {
        func song(_ id: String, art: String?) -> SavedSong {
            SavedSong(videoId: id, title: id, artist: "Amy", artworkURL: art.flatMap(URL.init(string:)), duration: 200,
                      bytes: 1_000, fileName: "\(id).caf", savedAt: Date(timeIntervalSince1970: 1_000))
        }
        let library = OfflineLibrary(songs: [
            song("a", art: "https://lh3.googleusercontent.com/a"), // copy present
            song("b", art: "https://lh3.googleusercontent.com/b"), // copy missing
            song("c", art: nil),                                    // no address
            song("d", art: "http://example.com/d"),                 // not https
        ])
        XCTAssertEqual(library.missingArtwork(["a.caf", "a.jpg", "b.caf", "c.caf", "d.caf"]).map(\.videoId), ["b"])
        XCTAssertEqual(library.missingArtwork(["a.jpg", "b.jpg"]), [])
    }
}
