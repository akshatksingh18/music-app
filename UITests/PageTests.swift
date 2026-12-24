import XCTest

/// Walks through every other page, menu and option a person can reach and keeps a screenshot of
/// each, to look over by eye; fails when one does not open.
final class PageTests: ScreenCase {
    /// Back to the page before, by its bar's first button.
    private func back() {
        let button = app.navigationBars.buttons.firstMatch
        if button.waitForExistence(timeout: 5) { button.tap() }
    }

    /// Closes an open menu without choosing anything.
    private func closeMenu() {
        app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.03)).tap()
        Thread.sleep(forTimeInterval: 0.8)
    }

    /// Scrolls down until `element` can be tapped.
    private func reach(_ element: XCUIElement) {
        for _ in 0..<8 where !(element.exists && element.isHittable) { app.swipeUp() }
    }

    func testEverySettingsPage() {
        tap(app.buttons["Settings"].firstMatch, "Settings")
        keep("Settings")
        for page in ["Playback & lyrics", "Downloads & storage", "Home & Library", "Privacy & history",
                     "Backup & restore", "Account & sync", "Wake-up alarm", "About & diagnostics"] {
            let row = button(containing: page)
            reach(row)
            tap(row, page)
            XCTAssertTrue(app.navigationBars[page].waitForExistence(timeout: 5), "\(page) opens")
            keep("Settings, \(page)")
            app.swipeUp()
            keep("Settings, \(page), further")
            if page == "Home & Library" || page == "About & diagnostics" {
                let deeper = app.buttons[page == "Home & Library" ? "Order of sections" : "Tests and log"].firstMatch
                reach(deeper)
                tap(deeper, "the page inside \(page)")
                keep("Settings, \(page), inside")
                app.swipeUp()
                keep("Settings, \(page), inside, further")
                back()
            }
            back()
            app.swipeDown()
        }
        let search = app.textFields["Search settings"].firstMatch
        tap(search, "Search settings")
        search.typeText("lyrics")
        keep("Settings, searched")
    }

    func testEveryLibraryPage() {
        tap(app.buttons["Your Library"].firstMatch, "Your Library")
        for part in ["Playlists", "Downloaded", "Albums", "Artists", "Songs"] {
            tap(app.buttons[part].firstMatch, part)
            keep("Library, \(part)")
        }
        tap(app.buttons["Playlists"].firstMatch, "Playlists")
        tap(app.buttons["Grid view"].firstMatch, "Grid view")
        keep("Library, grid")
        tap(app.buttons["List view"].firstMatch, "List view")
        tap(button(containing: "Travel"), "a folder")
        keep("Folder")
        back()
        tap(button(containing: "Short and loved"), "a smart playlist")
        keep("Smart playlist page")
        back()
        tap(app.buttons["Library tools"].firstMatch, "Library tools")
        for page in ["Downloads", "Listen later", "Bookmarks", "Hidden", "Recently deleted"] {
            let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", page)).firstMatch
            reach(row)
            tap(row, page)
            keep(page)
            if page == "Downloads" {
                let storage = app.buttons["Storage"].firstMatch
                if storage.waitForExistence(timeout: 2) {
                    reach(storage)
                    storage.tap()
                    keep("Storage")
                    back()
                }
            }
            back()
        }
        tap(app.buttons["Search your library"].firstMatch, "Search your library")
        keep("Search your library")
        back()
        tap(app.buttons["Add"].firstMatch, "Add")
        keep("Library, Add")
        tap(app.buttons["Import from Spotify or CSV"].firstMatch, "Import")
        keep("Import from Spotify")
    }

    func testPlaylistOptions() {
        openPlaylist()
        tap(app.buttons["More"].firstMatch, "playlist menu")
        keep("Playlist menu")
        closeMenu()
        tap(app.buttons["Sort and filter"].firstMatch, "Sort and filter")
        keep("Playlist, sort and filter")
        closeMenu()
        app.staticTexts["Northbound"].firstMatch.press(forDuration: 1.2)
        keep("Song, held")
        closeMenu()
        tap(app.buttons["More for Glass Harbour"].firstMatch, "song options")
        keep("Song options")
        app.swipeUp()
        keep("Song options, further")
        let code = app.buttons["QR code"].firstMatch
        reach(code)
        tap(code, "QR code")
        keep("QR code")
        back()
        tap(app.buttons["More for Glass Harbour"].firstMatch, "song options again")
        let add = app.buttons["Add to playlist"].firstMatch
        tap(add, "Add to playlist")
        keep("Save to")
    }

    func testPlayerOptions() {
        tap(miniPlayer, "mini player")
        let sleep = app.buttons["Sleep timer"].firstMatch
        tap(sleep, "Sleep timer")
        keep("Sleep timer")
        closeMenu()
        // Closing the menu near the top can also pull the player down.
        if !sleep.isHittable { tap(miniPlayer, "mini player again") }
        tap(app.buttons["More"].firstMatch, "More")
        XCTAssertTrue(app.navigationBars["Song options"].waitForExistence(timeout: 5), "the last song has its options")
        keep("Player options")
        let car = app.buttons["Car mode"].firstMatch
        reach(car)
        keep("Player options, further")
        tap(car, "Car mode")
        tap(app.buttons["Close car mode"].firstMatch, "Close car mode", keeping: "Car mode")
        tap(app.buttons["Open queue"].firstMatch, "Open queue")
        tap(app.buttons["History"].firstMatch, "History")
        keep("Queue, history")
        tap(app.buttons["Save as playlist"].firstMatch, "Save as playlist")
        keep("Queue, save as playlist")
    }

    func testStatsPages() {
        tap(app.buttons["Your Library"].firstMatch, "Your Library")
        tap(app.buttons["Library tools"].firstMatch, "Library tools")
        tap(button(containing: "Your stats"), "Your stats")
        tap(app.buttons["Quiz"].firstMatch, "Quiz")
        keep("Listening quiz")
    }

    func testSearch() {
        tap(app.buttons["Search"].firstMatch, "Search")
        let field = app.textFields.firstMatch
        tap(field, "the search field")
        keep("Search, recent")
        field.typeText("glass harbour\n")
        keep("Search, results")
    }

    /// Larger text, as set in iOS: nothing cut off or on top of something else.
    func testLargerText() {
        app.terminate()
        app.launchArguments = ["-demo", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityM"]
        app.launch()
        keep("Larger text, Home")
        tap(app.buttons["Your Library"].firstMatch, "Your Library")
        keep("Larger text, Library")
        tap(app.buttons["Open queue"].firstMatch, "Open queue")
        keep("Larger text, Queue")
        tap(app.buttons["Done"].firstMatch, "Done")
        tap(app.buttons["Settings"].firstMatch, "Settings")
        keep("Larger text, Settings")
    }
}
