import Foundation
import MusicCore
import XCTest

/// The downloads list drops a damaged song alone, and files no song owns are found.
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
}
