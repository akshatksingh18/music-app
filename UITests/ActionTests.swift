import XCTest

/// Presses what the other tests only look at, on the made-up library, and checks what each does:
/// deleting, restoring, sorting, hiding, folders and switches. Playing itself needs a real song,
/// so it is checked on the iPhone.
final class ActionTests: ScreenCase {
    /// The row of the Library or a list that starts with `title`.
    private func row(_ title: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", title)).firstMatch
    }

    func testPlaylistMenu() {
        openPlaylist()
        choose("Rename", from: pageMenu)
        answer("Late Drive", "Save")
        expect(app.navigationBars["Late Drive"], "the playlist has its new name")
        choose("Add description", from: pageMenu)
        answer("For the road", "Save")
        expect(app.descendants(matching: .any)["For the road"].firstMatch, "the description shows")
        keep("Playlist, renamed with a description")
        for option in ["Add new songs at the top", "Keep plays private", "Add songs I like here too"] {
            choose(option, from: pageMenu)
        }
        expect(app.staticTexts["Plays kept private"].firstMatch, "private plays are on")
        expect(app.staticTexts["Songs you like go here too"].firstMatch, "liked songs go here")
        keep("Playlist, its switches on")
        choose("Unpin", from: pageMenu)
        choose("Pin to top of Library", from: pageMenu)

        for order in ["Title", "Artist", "Most played", "Recently played", "Your order"] {
            choose(order, from: app.buttons["Sort and filter"].firstMatch)
            if order == "Title" {
                expect(app.staticTexts["A Very Long Song Title That Has To Be Cut Short Somewhere"].firstMatch, "sorted by title")
                keep("Playlist, by title")
            }
        }
        choose("Downloaded only", from: app.buttons["Sort and filter"].firstMatch)
        expect(app.staticTexts["No songs downloaded yet."].firstMatch, "nothing is downloaded")
        choose("Downloaded only", from: app.buttons["Sort and filter"].firstMatch)

        choose("Duplicate", from: pageMenu)
        XCTAssertTrue(app.navigationBars.firstMatch.waitForExistence(timeout: 5))
        keep("Playlist, duplicated")
        back()
        choose("Combine with", from: pageMenu)
        tap(app.buttons["Running"].firstMatch, "Running")
        keep("Playlist, combined")
        back()

        choose("Delete playlist", from: pageMenu)
        keep("Playlist, delete question")
        tap(app.buttons.matching(identifier: "Delete playlist").allElementsBoundByIndex.last ?? app.buttons["Delete playlist"], "Delete playlist")
        openDrawer("Recently deleted")
        tap(app.buttons["Restore Late Drive"].firstMatch, "Restore")
        expectGone(app.buttons["Restore Late Drive"].firstMatch, "the restored playlist leaves the page")
        app.staticTexts["Old Mix"].firstMatch.swipeLeft()
        tap(app.buttons["Delete now"].firstMatch, "Delete now")
        tap(app.buttons["Delete Old Mix"].firstMatch, "Delete Old Mix")
        expect(app.staticTexts["Nothing deleted lately"].firstMatch, "the page is empty and says so")
        keep("Recently deleted, empty")
        back()
        openLibrary("Playlists")
        expect(row("Late Drive"), "the restored playlist is back in Your Library")
    }

    func testPickingSongs() {
        openPlaylist()
        tap(app.buttons["Edit"].firstMatch, "Edit")
        app.swipeUp()
        tap(app.staticTexts["Marigold"].firstMatch, "Marigold")
        tap(app.staticTexts["Static Bloom"].firstMatch, "Static Bloom")
        expect(app.staticTexts["2 picked"], "two songs are picked")
        tap(app.buttons["Play next"].firstMatch, "Play next")
        tap(app.buttons["Add to queue"].firstMatch, "Add to queue")
        choose("Sunday Kitchen", from: app.buttons["Add to playlist"].firstMatch)
        keep("Songs picked, added to a playlist")
        choose("Move to top", from: app.buttons["Move"].firstMatch)
        app.swipeDown()
        keep("Songs picked, moved to the top")
        choose("Move to bottom", from: app.buttons["Move"].firstMatch)
        tap(app.buttons["Remove"].firstMatch, "Remove")
        expect(app.staticTexts["Pick songs"], "nothing is picked any more")
        keep("Songs picked, removed")
        tap(app.buttons["Undo"].firstMatch, "Undo")
        tap(app.navigationBars.buttons["Done"].firstMatch, "Done")
        expect(app.staticTexts["16 songs"].exists ? app.staticTexts["16 songs"] : app.staticTexts.matching(
            NSPredicate(format: "label CONTAINS '16 songs'")).firstMatch, "Undo brings both songs back")
    }

    /// Opens the song's options and chooses one, inside a submenu when named.
    private func pick(_ option: String, in menu: String? = nil) {
        let more = app.buttons["More for Northbound"].firstMatch
        bring(more)
        tap(more, "options of Northbound")
        _ = songOptions.waitForExistence(timeout: 5)
        let first = row(menu ?? option)
        bring(first)
        tap(first, menu ?? option)
        // A group opens its choices under it, scrolled to the top.
        if menu != nil {
            Thread.sleep(forTimeInterval: 0.6)
            reach(row(option))
            tap(row(option), option)
        }
        Thread.sleep(forTimeInterval: 1)
    }

    func testSongMenu() {
        openPlaylist()
        pick("Remove from liked songs")
        pick("Save to liked songs")
        pick("Play next")
        pick("Add to queue")
        pick("Listen later")
        pick("Remove from Listen later")
        pick("Keep in Speed dial")
        pick("Remove from Speed dial")
        pick("Keep in Speed dial")
        keep("Playlist, a song's options tried")
        pick("Song credits")
        expect(app.navigationBars["Song credits"], "the credits open")
        Thread.sleep(forTimeInterval: 6)
        keep("Song credits")
        tap(app.buttons["Close"].firstMatch, "Close")
        tap(app.buttons["Home"].firstMatch, "Home")
        let dial = app.staticTexts["Speed dial"].firstMatch
        reach(dial)
        expect(dial, "Home has the Speed dial")
        app.swipeUp(velocity: .slow)
        keep("Home, a song kept in Speed dial")
        tap(app.buttons["Edit Speed dial"].firstMatch, "Edit Speed dial")
        expect(app.navigationBars["Edit Speed dial"], "its songs can be put in order")
        keep("Edit Speed dial")
        tap(app.buttons["Done"].firstMatch, "Done")
    }

    func testHidingSongs() {
        openPlaylist()
        pick("Snooze for 30 days", in: "Hide or snooze")
        pick("Unsnooze", in: "Hide or snooze")
        pick("Don't suggest this song", in: "Hide or snooze")
        pick("Keep its plays private", in: "Hide or snooze")
        pick("Don't suggest Mira Vale", in: "Hide or snooze")
        pick("Never play this song", in: "Hide or snooze")
        keep("Song hidden in a playlist")
        openLibrary()
        openDrawer("Hidden")
        keep("Hidden, every kind")
        let song = app.staticTexts["Northbound"].firstMatch
        reach(song)
        song.swipeLeft()
        tap(app.buttons["Unhide"].firstMatch, "Unhide")
        keep("Hidden, one song back")
    }

    func testLibraryOptions() {
        openLibrary()
        choose("Name", from: app.buttons["Recents"].firstMatch)
        keep("Library, by name")
        choose("Creator", from: app.buttons["Name"].firstMatch)
        keep("Library, by creator")
        choose("New playlist", from: app.buttons["Add"].firstMatch)
        answer("Fresh", "Create")
        expect(app.navigationBars["Fresh"], "the new playlist opens")
        expect(app.staticTexts["Add songs here, or choose Add to playlist from a song’s menu."].firstMatch, "an empty playlist says what to do")
        keep("Playlist, empty")
        tap(app.buttons["More"].firstMatch, "More")
        expect(app.buttons["Delete playlist"].firstMatch, "an empty playlist still has its menu")
        closeMenu()
        back()
        showPart("Playlists")
        expect(row("Fresh"), "the new playlist is in the list")

        let running = row("Running")
        reach(running)
        running.press(forDuration: 1.2)
        keep("Library, playlist held")
        tap(app.buttons["Move to folder"].firstMatch, "Move to folder")
        tap(app.buttons["New folder"].firstMatch, "New folder")
        answer("Sport", "Create")
        app.swipeDown()
        tap(row("Sport"), "the new folder")
        expect(row("Running"), "the playlist is in its folder")
        choose("Rename", from: app.buttons["More"].firstMatch)
        answer("Gym", "Rename")
        expect(app.navigationBars["Gym"], "the folder has its new name")
        choose("Remove folder", from: app.buttons["More"].firstMatch)
        expectGone(row("Gym"), "the folder is gone")

        showPart("Artists")
        let artist = row("Mira Vale")
        artist.press(forDuration: 1.2)
        tap(app.buttons["Pin to Library"].firstMatch, "Pin to Library")
        Thread.sleep(forTimeInterval: 1)
        artist.press(forDuration: 1.2)
        tap(app.buttons["Unfollow"].firstMatch, "Unfollow")
        showPart("Playlists")
        app.swipeDown()
        let pin = app.buttons["Mira Vale, pinned"].firstMatch
        expect(pin, "the pinned artist is at the top")
        keep("Library, with a pin")
        pin.press(forDuration: 1.2)
        let edit = app.buttons["Edit pins"].firstMatch
        if edit.waitForExistence(timeout: 5), !edit.isHittable { app.swipeUp() }
        tap(edit, "Edit pins")
        keep("Edit pins")
        tap(app.buttons["Done"].firstMatch, "Done")
    }

    func testLikedSongs() {
        openLibrary("Songs")
        let menu = app.buttons["Sort and filter"].firstMatch
        for option in ["Title", "Artist", "Most played", "Recently liked", "Not played yet"] { choose(option, from: menu) }
        keep("Liked songs, not played yet")
        tap(app.buttons["Not played yet"].firstMatch, "the Not played yet chip")
        choose("Select songs", from: pageMenu)
        let song = app.staticTexts["Northbound"].firstMatch
        reach(song)
        tap(song, "Northbound")
        expect(app.staticTexts["1 picked"], "a tap picks the song")
        keep("Liked songs, picking")
        let remove = app.buttons["Remove from liked songs"].firstMatch
        if !remove.isHittable { app.swipeDown() }
        tap(remove, "Remove from liked songs")
        expectGone(app.staticTexts["Northbound"].firstMatch, "the song is no longer liked")
        tap(app.buttons["Undo"].firstMatch, "Undo")
        expect(app.staticTexts["Northbound"].firstMatch, "Undo likes it again")
        tap(app.buttons["Done selecting"].firstMatch, "the bar's ✕")
        expectGone(app.staticTexts["Pick songs"], "picking is over")
    }

    /// Your Library's Liked songs row opens the list as a page, not the Songs filter.
    func testLikedSongsPage() {
        openLibrary()
        tap(row("Liked songs"), "Liked songs")
        expect(app.buttons["Sort and filter"].firstMatch, "the page opens")
        keep("Liked songs, its page")
        choose("Title", from: app.buttons["Sort and filter"].firstMatch)
        back()
        tap(row("Liked songs"), "Liked songs again")
        expect(app.staticTexts["Title"].firstMatch, "the sort is kept")
        back()
        expect(row("Liked songs"), "back in Your Library")
    }

    func testDrawerSwipe() {
        let page = app.windows.firstMatch
        func drag(from: CGFloat, to: CGFloat, at y: CGFloat, speed: XCUIGestureVelocity = .default) {
            page.coordinate(withNormalizedOffset: CGVector(dx: from, dy: y))
                .press(forDuration: 0.05, thenDragTo: page.coordinate(withNormalizedOffset: CGVector(dx: to, dy: y)),
                       withVelocity: speed, thenHoldForDuration: 0)
        }
        let inside = app.buttons["Listening history"].firstMatch
        for tab in ["Home", "Search", "Your Library"] {
            tap(app.buttons[tab].firstMatch, tab)
            drag(from: 0.2, to: 0.9, at: 0.5)
            expect(inside, "a swipe right on \(tab) opens the side menu")
            keep("Side menu, swiped in on \(tab)")
            // From a row, which the swipe must not open.
            drag(from: 0.8, to: 0.1, at: inside.frame.midY / page.frame.height)
            expectGone(inside, "a swipe left closes it")
            XCTAssertTrue(app.buttons["Menu"].firstMatch.isHittable, "and opens no page from \(tab)")
            // Too short to mean it, and too slow for a flick.
            drag(from: 0.3, to: 0.42, at: 0.5, speed: 150)
            expectGone(inside, "a short swipe on \(tab) opens nothing")
        }
        // On the mini player a swipe changes the song: never a tap on it, nor the side menu.
        let bar = miniPlayer.frame.midY / page.frame.height
        for (from, to) in [(0.6, 0.15), (0.15, 0.6)] {
            drag(from: from, to: to, at: bar)
            expectGone(inside, "no side menu from the mini player")
            XCTAssertTrue(miniPlayer.isHittable, "a swipe on the mini player leaves the player closed")
        }
        // A row of chips scrolled along goes back first.
        let chips = app.buttons["Playlists"].firstMatch
        let y = chips.frame.midY / page.frame.height
        drag(from: 0.9, to: 0.2, at: y)
        drag(from: 0.4, to: 0.9, at: y)
        expectGone(inside, "the chips scroll back instead")
        // A page further in keeps iOS's swipe back.
        openPlaylist()
        drag(from: 0.3, to: 0.95, at: 0.5)
        expectGone(inside, "no side menu on a playlist")
    }

    /// Holding a row or card opens its options and does nothing else.
    func testHolding() {
        openLibrary()
        let running = row("Running")
        reach(running)
        running.press(forDuration: 1)
        XCTAssertTrue(songOptions.waitForExistence(timeout: 5), "a held playlist shows its options")
        keep("Library, playlist held")
        closeMenu()
        expectGone(songOptions, "a tap above closes them")
        XCTAssertTrue(row("Running").isHittable, "holding does not open the playlist")
        bring(row("Liked songs"))
        row("Liked songs").press(forDuration: 1)
        XCTAssertTrue(songOptions.waitForExistence(timeout: 5), "Liked songs held shows its options")
        expect(app.buttons["Shuffle"].firstMatch, "with Shuffle")
        keep("Library, Liked songs held")
        closeMenu()
        expectGone(songOptions, "a tap above closes them")
        openPlaylist()
        app.staticTexts["Glass Harbour"].firstMatch.press(forDuration: 1)
        XCTAssertTrue(songOptions.waitForExistence(timeout: 5), "a held song shows its options")
        closeMenu()
        expectGone(songOptions, "a tap above closes them")
    }

    func testSmartPlaylist() {
        openLibrary("Playlists")
        let smart = row("Short and loved")
        reach(smart)
        tap(smart, "the smart playlist")
        choose("Edit rules", from: pageMenu)
        expect(app.navigationBars["Edit rules"], "its rules open")
        keep("Smart playlist, edit rules")
        tap(app.switches["Downloaded only"].firstMatch.switches.firstMatch.exists
            ? app.switches["Downloaded only"].firstMatch.switches.firstMatch : app.switches["Downloaded only"].firstMatch, "Downloaded only")
        tap(app.buttons["Save"].firstMatch, "Save")
        expect(app.staticTexts["No songs match these rules yet."].firstMatch, "the new rule counts")
        keep("Smart playlist, no matches")
        choose("Duplicate", from: pageMenu)
        tap(app.buttons["Save"].firstMatch, "Save the copy")
        choose("Delete smart playlist", from: pageMenu)
        tap(app.buttons["Delete"].firstMatch, "Delete")
        expectGone(app.navigationBars["Short and loved"], "the page closes")
        keep("Library, smart playlist deleted")
    }

    func testQuizRound() {
        openLibrary()
        openDrawer("Your stats")
        tap(app.buttons["Quiz"].firstMatch, "Quiz")
        let again = app.buttons["Play again"].firstMatch
        for _ in 0..<12 where !again.exists {
            let count = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Question '")).firstMatch
            guard count.waitForExistence(timeout: 5) else { break }
            // The first choice, below the question.
            app.windows.firstMatch.coordinate(withNormalizedOffset: .zero)
                .withOffset(CGVector(dx: app.windows.firstMatch.frame.midX, dy: count.frame.maxY + 95)).tap()
            let next = app.buttons["See score"].firstMatch.exists ? app.buttons["See score"].firstMatch : app.buttons.matching(identifier: "Next").allElementsBoundByIndex.last
            keep("Quiz, answered")
            next?.tap()
        }
        expect(again, "the quiz ends with a score")
        keep("Quiz, score")
        tap(again, "Play again")
        expect(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Question 1 '")).firstMatch, "a new round starts")
        tap(app.buttons["Done"].firstMatch, "Done")
    }

    func testTimerAndSpeed() {
        tap(miniPlayer, "mini player")
        let sleep = app.buttons["Sleep timer"].firstMatch
        for option in ["5 minutes", "Add 10 minutes", "After 3 songs", "One more song"] {
            choose(option, from: sleep)
            wait(for: [expectation(for: NSPredicate(format: "value == 'On'"), evaluatedWith: sleep)], timeout: 5)
        }
        keep("Player, sleep timer on")
        choose("Turn off", from: sleep)
        wait(for: [expectation(for: NSPredicate(format: "value == 'Off'"), evaluatedWith: sleep)], timeout: 5)

        tap(app.buttons["More"].firstMatch, "More")
        let speed = row("Speed: ")
        _ = songOptions.waitForExistence(timeout: 5)
        reach(speed)
        tap(speed, "Speed")
        keep("Player, speeds")
        tap(app.buttons.matching(NSPredicate(format: "label BEGINSWITH '1.5'")).firstMatch, "1.5 times")
        tap(app.buttons["More"].firstMatch, "More, again")
        expect(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Speed: 1.5'")).firstMatch, "the speed is kept")
        reach(row("Private session"))
        tap(row("Private session"), "Private session")
        tap(app.buttons["More"].firstMatch, "More, in private")
        reach(row("End private session"))
        expect(row("End private session"), "the private session is on")
        keep("Player options, private session on")
        tap(row("End private session"), "End private session")
    }

    func testBookmarksAndSearches() {
        openLibrary()
        openDrawer("Bookmarks")
        app.staticTexts["Long Way Down"].firstMatch.press(forDuration: 1.2)
        keep("Bookmark, held")
        tap(app.buttons["Delete"].firstMatch, "Delete")
        expect(app.staticTexts["No bookmarks"].firstMatch, "the page says it is empty")
        tap(app.buttons["Undo"].firstMatch, "Undo")
        expect(app.staticTexts["Long Way Down"].firstMatch, "Undo brings the bookmark back")

        tap(app.buttons["Search"].firstMatch, "Search")
        tap(app.textFields.firstMatch, "the search field")
        app.buttons["mira vale"].firstMatch.press(forDuration: 1.2)
        tap(app.buttons["Remove from recent searches"].firstMatch, "Remove from recent searches")
        expectGone(app.buttons["mira vale"].firstMatch, "the search is forgotten")
        tap(app.buttons["Clear"].firstMatch, "Clear")
        expectGone(app.staticTexts["Recent searches"].firstMatch, "all searches are forgotten")
        keep("Search, no recent searches")
    }

    /// Every switch in Settings turns and turns back. Left out: the account's own (signed out here)
    /// and the alarm, which asks iOS for permission.
    func testSettingsSwitches() {
        openDrawer("Settings")
        for page in ["Playback & lyrics", "Downloads & storage", "Home & Library", "Privacy & history"] {
            let link = button(containing: page)
            reach(link)
            tap(link, page)
            _ = app.navigationBars[page].waitForExistence(timeout: 5)
            var done = Set<String>()
            for _ in 0..<8 {
                let before = done.count
                for toggle in app.switches.allElementsBoundByIndex {
                    guard toggle.exists, toggle.isHittable, !toggle.label.isEmpty, !done.contains(toggle.label) else { continue }
                    let name = toggle.label, old = toggle.value as? String
                    done.insert(name)
                    let same = app.switches[name].firstMatch
                    let knob = CGVector(dx: 0.93, dy: 0.5)
                    same.coordinate(withNormalizedOffset: knob).tap()
                    Thread.sleep(forTimeInterval: 0.6)
                    if (same.value as? String) == old { XCTFail("\(page): \(name) does not turn") }
                    same.coordinate(withNormalizedOffset: knob).tap()
                    Thread.sleep(forTimeInterval: 0.6)
                }
                app.swipeUp()
                if done.count == before { break }
            }
            keep("Settings, \(page), switches tried")
            XCTAssertFalse(done.isEmpty, "\(page) has switches")
            back()
            app.swipeDown()
        }
    }
}
