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
    }
}
