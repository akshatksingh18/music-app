import Foundation
import MusicCore
import XCTest

/// Places in long songs and downloaded lists drop a damaged entry alone.
final class KeptPlacesTests: XCTestCase {
    func testADamagedPlaceDropsAlone() throws {
        var places = LongPlaces()
        places.note(videoId: "a", position: 300, duration: 3_600, at: Date(timeIntervalSince1970: 1_000))
        places.note(videoId: "b", position: 600, duration: 3_600, at: Date(timeIntervalSince1970: 2_000))
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(places)) as? [String: Any])
        var list = try XCTUnwrap(object["places"] as? [Any])
        list.insert(["videoId": "c"], at: 1)
        object["places"] = list
        let read = try JSONDecoder().decode(LongPlaces.self, from: JSONSerialization.data(withJSONObject: object))
        XCTAssertEqual(read, places)
        XCTAssertEqual(try JSONDecoder().decode(LongPlaces.self, from: Data("{}".utf8)), LongPlaces())
    }

    func testADamagedListDropsAlone() throws {
        var lists = DownloadedLists()
        lists.keep("liked", songs: ["a", "b"])
        lists.keep("mix", songs: ["c"])
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(lists)) as? [String: Any])
        var known = try XCTUnwrap(object["known"] as? [String: Any])
        known["mix"] = "not a list"
        object["known"] = known
        let read = try JSONDecoder().decode(DownloadedLists.self, from: JSONSerialization.data(withJSONObject: object))
        XCTAssertEqual(read.listIds, ["liked"])
        XCTAssertEqual(try JSONDecoder().decode(DownloadedLists.self, from: JSONEncoder().encode(lists)), lists)
    }
}
