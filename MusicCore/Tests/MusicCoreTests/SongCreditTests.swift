import MusicCore
import XCTest

final class SongCreditTests: XCTestCase {
    /// As YouTube Music answers for a song, with made-up names.
    private let answer = """
    {"onResponseReceivedActions":[{"openPopupAction":{"popup":{"dismissableDialogRenderer":{"title":{"runs":[{"text":"Song credits"}]},
    "sections":[
    {"dismissableDialogContentSectionRenderer":{"title":{"runs":[{"text":"Performed by"}]},"subtitle":{"runs":[{"text":"Mira Vale"}]}}},
    {"dismissableDialogContentSectionRenderer":{"title":{"runs":[{"text":"Written by"}]},
     "subtitle":{"runs":[{"text":"Juno Park"},{"text":"\\n"},{"text":"Mira Vale"}]}}},
    {"dismissableDialogContentSectionRenderer":{"title":{"runs":[{"text":"Produced by"}]}}}]}}}}]}
    """

    func testReadsEachRoleAndItsNames() throws {
        let credits = CatalogParser.credits(in: try CatalogParser.object(from: Data(answer.utf8)))
        XCTAssertEqual(credits, [SongCredit(role: "Performed by", names: ["Mira Vale"]),
                                 SongCredit(role: "Written by", names: ["Juno Park", "Mira Vale"])])
        XCTAssertEqual(CatalogParser.creditsBrowseId(of: "abc"), "MPTCabc")
    }

    func testASongWithoutCreditsHasNone() {
        XCTAssertTrue(CatalogParser.credits(in: ["onResponseReceivedActions": [["openPopupAction": ["popup": ["dismissableDialogRenderer": [String: Any]()]]]]]).isEmpty)
        XCTAssertTrue(CatalogParser.credits(in: [String: Any]()).isEmpty)
    }
}
