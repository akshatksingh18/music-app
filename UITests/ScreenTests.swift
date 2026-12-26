import XCTest

/// Opens the app's main screens, keeps a screenshot of each and checks that every page's end
/// stops above the mini player; tries the queue and the player.
final class ScreenTests: ScreenCase {
    func testTabs() {
        keep("Home")
        XCTAssertTrue(button(containing: "Night Drive, Paused").exists, "Home marks the list waiting in the player")
        XCTAssertEqual(app.webViews.count, 0, "the covered web page is hidden from VoiceOver")
        checkEnd(of: "Home")
        tap(app.buttons["Search"].firstMatch, "Search")
        keep("Search")
        XCTAssertFalse(app.keyboards.firstMatch.exists, "Search opens on its browse tiles, without the keyboard")
        tap(app.textFields.firstMatch, "the search field")
        expect(app.staticTexts["Recent searches"].firstMatch, "the field brings recent searches")
        keep("Search, recent")
        let keyboard = app.keyboards.firstMatch
        if keyboard.waitForExistence(timeout: 3), miniPlayer.exists {
            XCTAssertGreaterThanOrEqual(miniPlayer.frame.minY, keyboard.frame.minY, "the keyboard covers the player")
        }
        tap(app.buttons["Cancel"].firstMatch, "Cancel")
        let top = app.textFields.firstMatch.frame.minY
        app.swipeUp()
        XCTAssertTrue(app.textFields.firstMatch.isHittable, "the field stays as the tiles scroll")
        XCTAssertLessThan(app.textFields.firstMatch.frame.minY, top - 20, "and moves up as the title scrolls away")
        keep("Search, scrolled")
        expectGone(app.staticTexts["Recent searches"].firstMatch, "Cancel goes back to the tiles")
        checkEnd(of: "Search")
        tap(app.buttons["Your Library"].firstMatch, "Your Library")
        keep("Library")
        openDrawer()
        keep("Side drawer")
        app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.97, dy: 0.5)).tap()
        expectGone(app.buttons["Listening history"].firstMatch, "a tap beside the drawer closes it")
        checkEnd(of: "Library")
        tap(app.buttons["Create"].firstMatch, "Create")
        keep("Create")
        tap(app.buttons["Close Create"].firstMatch, "Close Create")
        expectGone(app.buttons["New smart playlist"].firstMatch, "the card closes")
    }

    func testPlaylistAndInsights() {
        openPlaylist()
        keep("Playlist")
        tap(app.buttons["Paper Lanterns"].firstMatch, "artist chip")
        keep("Playlist, one artist")
        // By place: a chip that has just been picked reads as not tappable to the test, not to a finger.
        app.buttons["Paper Lanterns"].firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        expect(app.staticTexts["Northbound"].firstMatch, "the picked chip clears with another tap")
        _ = pageMenu
        tap(app.buttons["Edit"].firstMatch, "Edit")
        app.swipeUp()
        // One in the middle of the screen after the swipe, clear of the bars and the mini player.
        tap(app.staticTexts["Echo Street"].firstMatch, "a song to pick")
        XCTAssertFalse(app.staticTexts["Pick songs"].exists, "tapping a song's name picks it")
        keep("Playlist, editing")
        tap(app.navigationBars.buttons["Done"].firstMatch, "Done")
        checkEnd(of: "Playlist")
        tap(pageMenu, "More")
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
        back()
        tap(pageMenu, "More")
        let list = app.buttons["Share as picture"].firstMatch
        _ = list.waitForExistence(timeout: 5)
        reach(list)
        tap(list, "Share as picture, the playlist")
        XCTAssertTrue(app.buttons["Share picture"].firstMatch.waitForExistence(timeout: 10), "the playlist's picture is made")
        keep("Playlist picture")
    }

    func testStats() {
        openDrawer("Your stats")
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
        openDrawer("Settings")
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
        openQueue()
        XCTAssertTrue(app.staticTexts["Next from: Night Drive"].waitForExistence(timeout: 10), "the list left is still there")
        expect(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Playing Night Drive'")).firstMatch,
               "the queue names the list left")
        keep("Queue")
        tap(app.buttons["History"].firstMatch, "History")
        expect(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'played before'")).firstMatch,
               "the songs played before")
        XCTAssertLessThan(app.staticTexts["Northbound"].firstMatch.frame.minY, app.staticTexts["Static Bloom"].firstMatch.frame.minY,
                          "the newest song is on top")
        keep("Queue, history")
        tap(app.buttons["History"].firstMatch, "History again")

        // Before anything is queued, while the rows are clear of the screen's bottom edge.
        let bars = app.descendants(matching: .any)["Reorder Small Hours"].firstMatch
        XCTAssertTrue(bars.waitForExistence(timeout: 5), "songs have bars")
        let above = app.descendants(matching: .any)["Reorder Northbound"].firstMatch
        // The bars move the song at once. Fast and with no hold: a slow drag passes through iOS's own
        // hold to reorder instead, whatever the bars do.
        bars.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            .press(forDuration: 0, thenDragTo: above.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.4)),
                   withVelocity: .fast, thenHoldForDuration: 0.5)
        Thread.sleep(forTimeInterval: 1)
        let dragged = app.staticTexts["Small Hours"].firstMatch.frame.minY < app.staticTexts["Northbound"].firstMatch.frame.minY
        keep("Queue, song dragged")
        XCTAssertTrue(dragged, "dragging the bars moves the song up")

        // From the bars: only up and down is theirs.
        drag("Marigold", from: 0.9, to: 0.05)
        if app.buttons["Remove"].firstMatch.waitForExistence(timeout: 2) { app.buttons["Remove"].firstMatch.tap() }
        XCTAssertTrue(app.staticTexts["Marigold"].waitForNonExistence(timeout: 5), "a swipe left removes the song")
        keep("Queue, song removed")
        // The player behind the queue has the same notice near its top; the queue's is the lowest.
        XCTAssertTrue(app.buttons["Undo"].firstMatch.waitForExistence(timeout: 5), "a removal can be undone")
        app.buttons.matching(identifier: "Undo").allElementsBoundByIndex.max { $0.frame.minY < $1.frame.minY }?.tap()
        XCTAssertTrue(app.staticTexts["Marigold"].waitForExistence(timeout: 5), "Undo brings it back")

        drag("Static Bloom", from: 0.15, to: 0.95)
        if app.buttons["Play next"].firstMatch.waitForExistence(timeout: 2) { app.buttons["Play next"].firstMatch.tap() }
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Next in queue'")).firstMatch.waitForExistence(timeout: 5), "a swipe right puts it at the top")
        XCTAssertLessThan(app.staticTexts["Static Bloom"].firstMatch.frame.minY, app.staticTexts["Northbound"].firstMatch.frame.minY)
        keep("Queue, song at the top")

        let shuffle = app.buttons["Shuffle"].firstMatch
        XCTAssertEqual(shuffle.value as? String, "Off")
        shuffle.tap()
        wait(for: [expectation(for: NSPredicate(format: "value == 'On'"), evaluatedWith: shuffle)], timeout: 5)
        keep("Queue, shuffled")
        choose("Shuffle again", from: app.buttons["Queue options"].firstMatch)
        keep("Queue, shuffled again")
        XCTAssertEqual(shuffle.value as? String, "On")
        shuffle.tap()
        wait(for: [expectation(for: NSPredicate(format: "value == 'Off'"), evaluatedWith: shuffle)], timeout: 5)
        XCTAssertLessThan(app.staticTexts["Small Hours"].firstMatch.frame.minY, app.staticTexts["Northbound"].firstMatch.frame.minY,
                          "in the order it had")
    }

    /// Pages that need YouTube Music (signed out): pictures only, as what it sends changes.
    func testOnlinePages() {
        tap(app.buttons["Search"].firstMatch, "Search")
        tap(app.textFields.firstMatch, "the search field")
        app.textFields.firstMatch.typeText("daft punk\n")
        let open = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'Daft Punk' AND (label CONTAINS 'Artist' OR label CONTAINS 'audience')")).firstMatch
        guard open.waitForExistence(timeout: 30) else { return keep("Online, no results") }
        open.tap()
        guard app.staticTexts["Popular"].firstMatch.waitForExistence(timeout: 30) else { return keep("Artist, not loaded") }
        Thread.sleep(forTimeInterval: 4)
        keep("Artist")
        for part in 1...4 {
            app.swipeUp()
            keep("Artist, part \(part)")
        }
        for _ in 0..<5 { app.swipeDown() }
        let song = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'One More Time'")).firstMatch
        if song.waitForExistence(timeout: 5) { song.tap() }
        Thread.sleep(forTimeInterval: 15)
        keep("Artist, song tapped")
        app.buttons["Save to Liked songs"].firstMatch.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: -200, dy: 22)).tap()
        Thread.sleep(forTimeInterval: 8)
        keep("Player, online")
        for part in 1...4 {
            app.swipeUp()
            keep("Player, online part \(part)")
        }
    }

    /// A long playlist of YouTube Music's, sorted (signed out; pictures only until it is open).
    func testOnlinePlaylist() {
        tap(app.buttons["Search"].firstMatch, "Search")
        tap(app.textFields.firstMatch, "the search field")
        app.textFields.firstMatch.typeText("80s hits\n")
        tap(app.buttons["Playlists"].firstMatch, "Playlists")
        let list = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] '80s' AND label CONTAINS[c] 'playlist'")).firstMatch
        guard list.waitForExistence(timeout: 30) else { return keep("Online playlist, no results") }
        list.tap()
        let sort = app.buttons["Sort songs"].firstMatch
        guard sort.waitForExistence(timeout: 30) else { return keep("Online playlist, not loaded or short") }
        keep("Online playlist")
        choose("Title", from: sort)
        for part in 1...2 { app.swipeUp(); keep("Online playlist by title, part \(part)") }
        choose("Select songs", from: pageMenu)
        let more = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'More for '")).firstMatch
        bring(more)
        app.windows.firstMatch.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: 160, dy: more.frame.midY)).tap()
        expect(app.staticTexts["1 picked"], "a tap picks the song")
        keep("Online playlist, picking")
        tap(app.buttons["Save to liked songs"].firstMatch, "Save to liked songs")
        tap(app.buttons["Done selecting"].firstMatch, "the bar's ✕")
        expectGone(app.staticTexts["1 picked"], "picking is over")
    }

    /// The YouTube Music page takes touches: a web view made too early in the launch crashes on
    /// the first one, and nobody can sign in. Nothing is signed in here.
    func testSignInPage() {
        let signIn = app.buttons["Sign in"].firstMatch
        XCTAssertTrue(signIn.waitForExistence(timeout: 60), "Home offers signing in")
        tap(signIn, "Sign in")
        let page = app.webViews.firstMatch
        XCTAssertTrue(page.waitForExistence(timeout: 20), "the page is on the screen")
        keep("Sign-in page")
        page.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        Thread.sleep(forTimeInterval: 2)
        XCTAssertEqual(app.state, .runningForeground, "the app survives a tap on the page")
        app.swipeUp()
        app.swipeDown()
        page.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).press(forDuration: 1)
        Thread.sleep(forTimeInterval: 2)
        XCTAssertEqual(app.state, .runningForeground, "the app survives scrolling and holding the page")
        keep("Sign-in page, touched")
        tap(app.buttons["Done"].firstMatch, "Done")
        expect(miniPlayer, "Done goes back to the app")
    }

    func testPlayer() {
        tap(miniPlayer, "mini player")
        XCTAssertTrue(app.buttons["Night Drive"].firstMatch.waitForExistence(timeout: 5), "the player names the list left")
        XCTAssertFalse(app.staticTexts["Nothing playing"].exists)
        XCTAssertTrue(app.staticTexts["1:01"].exists, "at the place it was left")
        XCTAssertTrue(app.buttons["Play"].firstMatch.exists, "and shows Play, not Pause")
        keep("Player")
        tap(app.buttons["Open queue"].firstMatch, "Open queue")
        // Repeat steps through its modes; taps just beside the small icon count.
        let repeatButton = app.buttons["Repeat"].firstMatch
        for mode in ["All", "One song", "Off"] {
            repeatButton.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).withOffset(CGVector(dx: 0, dy: 17)).tap()
            wait(for: [expectation(for: NSPredicate(format: "value == %@", mode), evaluatedWith: repeatButton)], timeout: 15)
        }
    }

    /// A swipe that starts on the artwork scrolls the page, every time.
    func testPlayerScrolls() {
        tap(miniPlayer, "mini player")
        let related = app.buttons["Shuffle"].firstMatch
        XCTAssertTrue(related.waitForExistence(timeout: 5))
        let page = app.windows.firstMatch
        func drag(from start: CGFloat, to end: CGFloat) {
            page.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: start))
                .press(forDuration: 0.05, thenDragTo: page.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: end)))
            Thread.sleep(forTimeInterval: 1)
        }
        var moves: [Int] = []
        for _ in 0..<6 {
            let before = related.frame.minY
            drag(from: 0.4, to: 0.2)
            moves.append(Int(before - related.frame.minY))
            if moves.count == 1 { keep("Player, scrolled") }
            drag(from: 0.45, to: 0.65)
        }
        XCTAssertTrue(moves.allSatisfy { $0 > 15 }, "the player scrolls from its artwork, moved by \(moves)")
        for _ in 0..<2 { drag(from: 0.4, to: 0.6) }
        if app.buttons["Close"].firstMatch.exists { drag(from: 0.3, to: 0.9) }
        expect(miniPlayer, "pulling the player down closes it")
        tap(miniPlayer, "mini player")
        XCTAssertTrue(related.waitForExistence(timeout: 5))
        page.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3))
            .press(forDuration: 0.02, thenDragTo: page.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.55)),
                   withVelocity: XCUIGestureVelocity(rawValue: 1500), thenHoldForDuration: 0)
        expectGone(related, "a short flick down closes it")
    }
}
