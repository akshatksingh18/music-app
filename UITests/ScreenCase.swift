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
        // Long pages make their lower rows only as they scroll in.
        if !element.waitForExistence(timeout: 6) { reach(element) }
        guard element.waitForExistence(timeout: 4) else {
            keep("missing \(name)")
            return XCTFail("\(name) is not on the screen", file: file, line: line)
        }
        // A chip past the edge of its row: drag the row, as a finger would.
        let screen = app.windows.firstMatch.frame
        for _ in 0..<4 {
            let middle = element.frame.midX
            guard middle > screen.maxX - 8 || middle < 8 else { break }
            let left: CGFloat = middle < 8 ? 1 : -1
            let row = app.windows.firstMatch.coordinate(withNormalizedOffset: .zero)
                .withOffset(CGVector(dx: screen.width * (0.5 - 0.3 * left), dy: element.frame.midY))
            row.press(forDuration: 0.05, thenDragTo: row.withOffset(CGVector(dx: screen.width * 0.6 * left, dy: 0)))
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
        for _ in 0..<30 {
            app.swipeUp(velocity: .fast)
            let end = pageEnd()
            // Shelves still arriving from YouTube Music make the page longer: carry on below them.
            if end == last, end <= miniPlayer.frame.minY + 1, !app.activityIndicators.firstMatch.exists { break }
            last = end
        }
        keep("\(page), end")
        let end = pageEnd()
        XCTAssertGreaterThan(end, 0, "\(page) shows text", file: file, line: line)
        XCTAssertLessThanOrEqual(end, miniPlayer.frame.minY + 1, "\(page) ends above the mini player", file: file, line: line)
    }

    /// Back to the page before, by its bar's first button.
    func back() {
        let button = app.navigationBars.buttons.firstMatch
        if button.waitForExistence(timeout: 5) { button.tap() }
    }

    /// Closes an open menu's sheet without choosing anything: a tap above it.
    func closeMenu() {
        let sheet = app.scrollViews["Song options"].firstMatch
        for _ in 0..<3 {
            // Just above a sheet of part height; a full one leaves only the strip at the top.
            let low = sheet.exists && sheet.frame.minY > 200
            app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: low ? 0.12 : 0.05)).tap()
            if sheet.waitForNonExistence(timeout: 2) { break }
        }
        Thread.sleep(forTimeInterval: 0.8)
    }

    /// Scrolls down until `element` can be tapped, letting the page come to rest: a menu's button
    /// tapped while it still moves opens nothing.
    func reach(_ element: XCUIElement) {
        for _ in 0..<8 where !(element.exists && element.isHittable) { app.swipeUp(); Thread.sleep(forTimeInterval: 0.8) }
    }

    /// Brings `element` clear of the bars, and of a message above them, from above or below. The
    /// system calls a row behind the mini player tappable, so its place decides.
    func bring(_ element: XCUIElement) {
        let screen = app.windows.firstMatch.frame
        let page = app.windows.firstMatch
        for turn in 0..<14 {
            var by: CGFloat = turn < 7 ? -0.3 : 0.3
            if element.exists {
                let middle = element.frame.midY
                if middle > 160, middle < screen.maxY - 230 { return }
                by = middle <= 160 ? 0.25 : -0.25
                // The end of a list stays low.
                if turn > 3, by < 0, element.isHittable { return }
            }
            page.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
                .press(forDuration: 0.05, thenDragTo: page.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5 + by)))
            Thread.sleep(forTimeInterval: 0.8)
        }
    }

    /// Taps a menu's button and then one of its choices.
    func choose(_ option: String, from menu: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        tap(menu, "the menu with \(option)", file: file, line: line)
        // An option that turns on and off is a switch.
        let choice = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@ AND elementType IN %@", option,
            [XCUIElement.ElementType.button.rawValue, XCUIElement.ElementType.switch.rawValue])).firstMatch
        if choice.waitForExistence(timeout: 5) { reach(choice) }
        tap(choice, option, file: file, line: line)
    }

    /// Types into an alert's field in place of what it holds, and taps its button.
    func answer(_ text: String, _ button: String, file: StaticString = #filePath, line: UInt = #line) {
        let alert = app.alerts.firstMatch
        guard alert.waitForExistence(timeout: 5) else { return XCTFail("no question for \(button)", file: file, line: line) }
        // A long description's field grows, so it is a text view.
        let field = alert.textFields.firstMatch.exists ? alert.textFields.firstMatch : alert.textViews.firstMatch
        field.tap()
        let old = field.value as? String ?? ""
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: old.count) + text)
        alert.buttons[button].firstMatch.tap()
    }

    func expect(_ element: XCUIElement, _ what: String, file: StaticString = #filePath, line: UInt = #line) {
        if !element.waitForExistence(timeout: 6) {
            keep("wrong, \(what)")
            XCTFail(what, file: file, line: line)
        }
    }

    func expectGone(_ element: XCUIElement, _ what: String, file: StaticString = #filePath, line: UInt = #line) {
        if !element.waitForNonExistence(timeout: 6) {
            keep("wrong, \(what)")
            XCTFail(what, file: file, line: line)
        }
    }

    func openLibrary(_ part: String? = nil) {
        tap(app.buttons["Your Library"].firstMatch, "Your Library")
        if let part { showPart(part) }
    }

    /// Picks one of the Library's chips; a picked one stands alone, so it is cleared first.
    func showPart(_ part: String) {
        let clear = app.buttons["Clear filter"].firstMatch
        if clear.waitForExistence(timeout: 1) { clear.tap(); Thread.sleep(forTimeInterval: 0.6) }
        tap(app.buttons[part].firstMatch, part)
    }

    /// The side drawer behind the picture at the top left, and one of its pages.
    func openDrawer(_ page: String? = nil, file: StaticString = #filePath, line: UInt = #line) {
        tap(app.buttons["Menu"].firstMatch, "Menu", file: file, line: line)
        Thread.sleep(forTimeInterval: 0.8)
        guard let page else { return }
        // The page behind can have a button of the same name.
        let found = app.buttons.matching(identifier: page).allElementsBoundByIndex.last { $0.isHittable }
        tap(found ?? app.buttons[page].firstMatch, page, file: file, line: line)
    }

    /// The queue, from the mini player's menu.
    func openQueue(file: StaticString = #filePath, line: UInt = #line) {
        miniPlayer.press(forDuration: 1.2)
        tap(app.buttons["Open queue"].firstMatch, "Open queue", file: file, line: line)
        expect(app.buttons["Queue options"].firstMatch, "the queue opens", file: file, line: line)
    }

    /// The ⋯ of a list's page, back at its top.
    var pageMenu: XCUIElement {
        let menu = app.buttons["More"].firstMatch
        _ = menu.waitForExistence(timeout: 5)
        // The list keeps a button that has scrolled away, and calls it tappable; its place decides.
        for _ in 0..<8 where !(menu.exists && menu.frame.minY > 130 && menu.frame.maxY < miniPlayer.frame.minY) {
            app.swipeDown()
            Thread.sleep(forTimeInterval: 0.6)
        }
        return menu
    }

    /// The sheet with a song's options.
    var songOptions: XCUIElement { app.descendants(matching: .any)["Song options"].firstMatch }

    func openPlaylist() {
        tap(app.buttons["Your Library"].firstMatch, "Your Library")
        tap(button(containing: "Night Drive"), "Night Drive")
    }
}
