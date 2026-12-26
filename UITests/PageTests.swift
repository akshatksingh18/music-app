import XCTest

/// Walks through every other page, menu and option a person can reach and keeps a screenshot of
/// each, to look over by eye; fails when one does not open.
final class PageTests: ScreenCase {
    func testEverySettingsPage() {
        openDrawer("Settings")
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
            showPart(part)
            keep("Library, \(part)")
            checkInView(part)
        }
        showPart("Playlists")
        tap(app.buttons["Grid view"].firstMatch, "Grid view")
        keep("Library, grid")
        tap(app.buttons["List view"].firstMatch, "List view")
        tap(button(containing: "Travel"), "a folder")
        keep("Folder")
        back()
        tap(button(containing: "Short and loved"), "a smart playlist")
        keep("Smart playlist page")
        back()
        for page in ["What's new", "Listening history", "Downloads", "Listen later", "Bookmarks", "Hidden", "Recently deleted"] {
            openDrawer(page)
            if page == "Listening history" { expect(app.staticTexts["Yesterday"].firstMatch, "the history is by day") }
            keep(page)
            if page == "Listening history" {
                let find = app.textFields["Find in history"].firstMatch
                tap(find, "Find in history")
                find.typeText("marigold\n")
                expectGone(app.staticTexts["Glass Harbour"].firstMatch, "only the songs found show")
                keep("Listening history, searched")
            }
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
        tap(pageMenu, "playlist menu")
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
        XCTAssertTrue(songOptions.waitForExistence(timeout: 5), "the last song has its options")
        keep("Player options")
        let car = app.buttons["Car mode"].firstMatch
        reach(car)
        keep("Player options, further")
        tap(car, "Car mode")
        tap(app.buttons["Close car mode"].firstMatch, "Close car mode", keeping: "Car mode")
        tap(app.buttons["Open queue"].firstMatch, "Open queue")
        tap(app.buttons["History"].firstMatch, "History")
        keep("Queue, history")
        choose("Save as playlist", from: app.buttons["Queue options"].firstMatch)
        keep("Queue, save as playlist")
    }

    func testStatsPages() {
        tap(app.buttons["Your Library"].firstMatch, "Your Library")
        openDrawer("Your stats")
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
        for filter in ["Artists", "Playlists", "Videos"] {
            tap(app.buttons[filter].firstMatch, filter)
            keep("Search, \(filter)")
            checkInView(filter)
        }
    }

    /// The card of a song without lyrics leads to the versions to pick from.
    func testOtherLyrics() {
        tap(miniPlayer, "mini player")
        let other = app.buttons["Other lyrics"].firstMatch
        XCTAssertTrue(other.waitForExistence(timeout: 30), "a song without lyrics offers other versions")
        tap(other, "Other lyrics")
        expect(app.navigationBars["Other lyrics"].firstMatch, "the versions open")
        Thread.sleep(forTimeInterval: 4)
        keep("Other lyrics")
        tap(app.buttons["Close"].firstMatch, "Close")
    }

    /// A pasted link names what it opens instead of being searched for.
    func testPastedLink() {
        tap(app.buttons["Search"].firstMatch, "Search")
        let field = app.textFields.firstMatch
        tap(field, "the search field")
        field.typeText("music.youtube.com/playlist?list=PLdemo0000")
        expect(app.buttons["Open this playlist"].firstMatch, "the link's playlist is offered")
        keep("Search, a pasted link")
    }

    /// A picked filter chip is not cut off at the screen's edge.
    private func checkInView(_ chip: String, file: StaticString = #filePath, line: UInt = #line) {
        let frame = app.buttons[chip].firstMatch.frame
        XCTAssertTrue(frame.minX >= 0 && frame.maxX <= app.frame.maxX,
                      "\(chip) is cut off at the edge: \(frame)", file: file, line: line)
    }

    /// Larger text, as set in iOS: nothing cut off or on top of something else.
    func testLargerText() {
        app.terminate()
        app.launchArguments = ["-demo", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityM"]
        app.launch()
        keep("Larger text, Home")
        tap(app.buttons["Your Library"].firstMatch, "Your Library")
        keep("Larger text, Library")
        openDrawer("Settings")
        keep("Larger text, Settings")
        openQueue()
        keep("Larger text, Queue")
    }
}
