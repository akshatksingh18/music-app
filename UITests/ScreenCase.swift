import XCTest

/// What the screen tests share: the app opened with the made-up library (`DemoLibrary`), and
/// screenshots, taps and the check that a page ends above the mini player.
class ScreenCase: XCTestCase {
    var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = true
        app = XCUIApplication()
        app.launchArguments = ["-demo"]
        app.launch()
        XCTAssertTrue(miniPlayer.waitForExistence(timeout: 30), "the mini player offers the last song")
    }

    var miniPlayer: XCUIElement { button(containing: "Resume ·") }

    func button(containing text: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label CONTAINS[c] %@", text)).firstMatch
    }

    func keep(_ name: String) {
        // Covers and page colours fade in.
        Thread.sleep(forTimeInterval: 1.5)
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    func tap(_ element: XCUIElement, _ name: String, keeping shot: String? = nil,
             file: StaticString = #filePath, line: UInt = #line) {
        guard element.waitForExistence(timeout: 10) else {
            keep("missing \(name)")
            return XCTFail("\(name) is not on the screen", file: file, line: line)
        }
        if let shot { keep(shot) }
        element.tap()
    }

    /// Where the lowest text of the page's own scroll view ends.
    func pageEnd() -> CGFloat {
        guard let root = try? app.snapshot() else { return 0 }
        var lowest: CGFloat = 0
        func walk(_ node: XCUIElementSnapshot, inPage: Bool) {
            let scrolls = [.scrollView, .collectionView, .table].contains(node.elementType)
            let inPage = inPage || (scrolls && node.frame.width > 300 && node.frame.height > 300)
            if inPage, node.elementType == .staticText, node.frame.height > 0, !node.label.isEmpty { lowest = max(lowest, node.frame.maxY) }
            node.children.forEach { walk($0, inPage: inPage) }
        }
        walk(root, inPage: false)
        return lowest
    }

    /// Scrolls to the end, keeps a screenshot, and checks the last line clears the mini player.
    func checkEnd(of page: String, file: StaticString = #filePath, line: UInt = #line) {
        var last: CGFloat = -1
        for _ in 0..<14 {
            app.swipeUp(velocity: .fast)
            let end = pageEnd()
            if end == last { break }
            last = end
        }
        keep("\(page), end")
        let end = pageEnd()
        XCTAssertGreaterThan(end, 0, "\(page) shows text", file: file, line: line)
        XCTAssertLessThanOrEqual(end, miniPlayer.frame.minY + 1, "\(page) ends above the mini player", file: file, line: line)
    }

    func openPlaylist() {
        tap(app.buttons["Your Library"].firstMatch, "Your Library")
        tap(button(containing: "Night Drive"), "Night Drive")
    }
}
