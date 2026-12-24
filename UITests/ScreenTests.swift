import XCTest

/// Opens the app's screens in the simulator with the made-up library (`DemoLibrary`), keeps a
/// screenshot of each and checks that every page's end stops above the mini player.
final class ScreenTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = true
        app = XCUIApplication()
        app.launchArguments = ["-demo"]
        app.launch()
        XCTAssertTrue(miniPlayer.waitForExistence(timeout: 30), "the mini player offers the last song")
    }

    private var miniPlayer: XCUIElement { button(containing: "Resume ·") }

    private func button(containing text: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label CONTAINS[c] %@", text)).firstMatch
    }

    private func keep(_ name: String) {
        // Covers and page colours fade in.
        Thread.sleep(forTimeInterval: 1.5)
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    private func tap(_ element: XCUIElement, _ name: String, file: StaticString = #filePath, line: UInt = #line) {
        guard element.waitForExistence(timeout: 10) else {
            keep("missing \(name)")
            return XCTFail("\(name) is not on the screen", file: file, line: line)
        }
        element.tap()
    }

    /// Where the lowest text of the page's own scroll view ends.
    private func pageEnd() -> CGFloat {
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
    private func checkEnd(of page: String, file: StaticString = #filePath, line: UInt = #line) {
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

    private func openPlaylist() {
        tap(app.buttons["Your Library"].firstMatch, "Your Library")
        tap(button(containing: "Night Drive"), "Night Drive")
    }

    func testTabs() {
        keep("Home")
        XCTAssertEqual(app.webViews.count, 0, "the covered web page is hidden from VoiceOver")
        checkEnd(of: "Home")
        tap(app.buttons["Search"].firstMatch, "Search")
        keep("Search")
        // Search opens with the keyboard; a drag on the page puts it away.
        let page = app.windows.firstMatch
        page.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.45))
            .press(forDuration: 0.05, thenDragTo: page.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.15)))
        checkEnd(of: "Search")
        tap(app.buttons["Your Library"].firstMatch, "Your Library")
        keep("Library")
        tap(app.buttons["Library tools"].firstMatch, "Library tools")
        keep("Library tools")
        tap(app.buttons["Library tools"].firstMatch, "Library tools again")
        checkEnd(of: "Library")
    }

    func testPlaylistAndInsights() {
        openPlaylist()
        keep("Playlist")
        tap(app.buttons["Paper Lanterns"].firstMatch, "artist chip")
        keep("Playlist, one artist")
        tap(app.buttons["Paper Lanterns"].firstMatch, "artist chip again")
        tap(app.navigationBars.buttons["Edit"].firstMatch, "Edit")
        app.swipeUp()
        // Not the first song: the mini player names that one too.
        tap(app.staticTexts["Marigold"].firstMatch, "a song to pick")
        XCTAssertFalse(app.staticTexts["Pick songs"].exists, "tapping a song's name picks it")
        keep("Playlist, editing")
        tap(app.navigationBars.buttons["Done"].firstMatch, "Done")
        checkEnd(of: "Playlist")
        tap(app.navigationBars.buttons["More"].firstMatch, "More")
        tap(app.buttons["Insights"].firstMatch, "Insights")
        keep("Insights")
        checkEnd(of: "Insights")
    }

    func testSongPicture() {
        openPlaylist()
        tap(app.buttons["More for Glass Harbour"].firstMatch, "song menu")
        keep("Song options")
        let share = app.buttons["Share as picture"].firstMatch
        for _ in 0..<5 where !share.isHittable { app.swipeUp() }
        tap(share, "Share as picture")
        XCTAssertTrue(app.buttons["Share picture"].firstMatch.waitForExistence(timeout: 10), "the picture is made")
        keep("Song picture")
    }

    func testStats() {
        tap(app.buttons["Your Library"].firstMatch, "Your Library")
        tap(button(containing: "stats"), "Stats")
        keep("Stats")
        let day = button(containing: " min · ")
        for _ in 0..<4 where !day.isHittable { app.swipeUp() }
        tap(day, "a day in the calendar")
        let hint = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Tap a day'")).firstMatch
        XCTAssertTrue(hint.waitForNonExistence(timeout: 5), "the day's line takes the hint's place")
        keep("Stats, calendar")
        checkEnd(of: "Stats")
    }

    func testBedtimeSettings() {
        tap(app.buttons["Settings"].firstMatch, "Settings")
        keep("Settings")
        tap(button(containing: "Playback & lyrics"), "Playback & lyrics")
        let bedtime = app.switches.matching(NSPredicate(format: "label CONTAINS 'Bedtime sleep timer'")).firstMatch
        for _ in 0..<4 where !bedtime.isHittable { app.swipeUp() }
        XCTAssertTrue(bedtime.exists, "the bedtime switch is in Playback")
        // The switch itself is at the row's end; the row's middle is its text.
        bedtime.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
        // Its hours open below it, perhaps past the screen's end.
        let until = app.staticTexts["Until"].firstMatch
        if !until.waitForExistence(timeout: 3) { app.swipeUp() }
        XCTAssertTrue(until.waitForExistence(timeout: 5), "its hours appear")
        keep("Bedtime")
    }

    func testSmartPlaylistRules() {
        tap(app.buttons["Your Library"].firstMatch, "Your Library")
        tap(app.buttons["Add"].firstMatch, "Add")
        tap(app.buttons["New smart playlist"].firstMatch, "New smart playlist")
        keep("Smart playlist")
        app.swipeUp()
        keep("Smart playlist, rules")
    }

    /// A sideways drag across the row that shows `title`.
    private func drag(_ title: String, from: CGFloat, to: CGFloat) {
        let row = app.staticTexts[title].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 5), "\(title) is in the queue")
        let window = app.windows.firstMatch
        let y = row.frame.midY / window.frame.height
        window.coordinate(withNormalizedOffset: CGVector(dx: from, dy: y))
            .press(forDuration: 0.05, thenDragTo: window.coordinate(withNormalizedOffset: CGVector(dx: to, dy: y)))
    }

    func testQueue() {
        tap(app.buttons["Open queue"].firstMatch, "Open queue")
        XCTAssertTrue(app.staticTexts["Next from Night Drive"].waitForExistence(timeout: 10), "the list left is still there")
        keep("Queue")

        // Before anything is queued, while the rows are clear of the screen's bottom edge.
        let bars = app.descendants(matching: .any)["Reorder Small Hours"].firstMatch
        XCTAssertTrue(bars.waitForExistence(timeout: 5), "songs have bars")
        bars.press(forDuration: 1, thenDragTo: app.descendants(matching: .any)["Reorder Northbound"].firstMatch,
                   withVelocity: .slow, thenHoldForDuration: 0.5)
        Thread.sleep(forTimeInterval: 1)
        keep("Queue, song dragged")
        XCTAssertLessThan(app.staticTexts["Small Hours"].firstMatch.frame.minY, app.staticTexts["Northbound"].firstMatch.frame.minY,
                          "holding the bars drags the song up")

        drag("Marigold", from: 0.85, to: 0.05)
        if app.buttons["Remove"].firstMatch.waitForExistence(timeout: 2) { app.buttons["Remove"].firstMatch.tap() }
        XCTAssertTrue(app.staticTexts["Marigold"].waitForNonExistence(timeout: 5), "a swipe left removes the song")
        keep("Queue, song removed")
        tap(app.buttons["Undo"].firstMatch, "Undo")
        XCTAssertTrue(app.staticTexts["Marigold"].waitForExistence(timeout: 5), "Undo brings it back")

        drag("Static Bloom", from: 0.15, to: 0.95)
        if app.buttons["Play next"].firstMatch.waitForExistence(timeout: 2) { app.buttons["Play next"].firstMatch.tap() }
        XCTAssertTrue(app.staticTexts["Added by you"].waitForExistence(timeout: 5), "a swipe right puts it at the top")
        XCTAssertLessThan(app.staticTexts["Static Bloom"].firstMatch.frame.minY, app.staticTexts["Northbound"].firstMatch.frame.minY)
        keep("Queue, song at the top")

        let shuffle = app.buttons["Shuffle"].firstMatch
        XCTAssertEqual(shuffle.value as? String, "Off")
        shuffle.tap()
        wait(for: [expectation(for: NSPredicate(format: "value == 'On'"), evaluatedWith: shuffle)], timeout: 5)
        keep("Queue, shuffled")
        shuffle.tap()
        wait(for: [expectation(for: NSPredicate(format: "value == 'Off'"), evaluatedWith: shuffle)], timeout: 5)
        XCTAssertLessThan(app.staticTexts["Small Hours"].firstMatch.frame.minY, app.staticTexts["Northbound"].firstMatch.frame.minY,
                          "in the order it had")
    }

    func testPlayer() {
        tap(miniPlayer, "mini player")
        XCTAssertTrue(app.staticTexts["WHERE YOU LEFT OFF"].waitForExistence(timeout: 5), "the player offers the last song")
        XCTAssertFalse(app.staticTexts["Nothing playing"].exists)
        XCTAssertTrue(app.staticTexts["1:01"].exists, "at the place it was left")
        XCTAssertTrue(app.buttons["Play"].firstMatch.exists, "and shows Play, not Pause")
        keep("Player")
        // A swipe that starts on the artwork still scrolls (a little: with nothing playing the
        // page has no cards and ends just past the screen).
        let related = app.buttons["Related music"].firstMatch
        let before = related.frame.minY
        let page = app.windows.firstMatch
        page.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.4))
            .press(forDuration: 0.05, thenDragTo: page.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.12)))
        XCTAssertLessThan(related.frame.minY, before - 15, "the player scrolls from its artwork")
        keep("Player, scrolled")
    }
}
