import XCTest

/// Presses what the other tests only look at, on the made-up library, and checks what each does:
/// deleting, restoring, sorting, hiding, folders and switches. Playing itself needs a real song,
/// so it is checked on the iPhone.
final class ActionTests: ScreenCase {
    private var pageMenu: XCUIElement { app.navigationBars.buttons["More"].firstMatch }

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
        tap(app.buttons["Library tools"].firstMatch, "Library tools")
        let deleted = row("Recently deleted")
        reach(deleted)
        tap(deleted, "Recently deleted")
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
        tap(app.navigationBars.buttons["Edit"].firstMatch, "Edit")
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
        // In full view and at rest first, or the tap only stops the scroll.
        for _ in 0..<3 where !more.exists { app.swipeDown() }
        reach(more)
        tap(more, "options of Northbound")
        for name in [menu, option].compactMap({ $0 }) {
            let choice = row(name)
            _ = choice.waitForExistence(timeout: 3)
            reach(choice)
            tap(choice, name)
        }
        Thread.sleep(forTimeInterval: 1)
    }

    func testSongMenu() {
        openPlaylist()
        pick("Remove from liked songs")
        pick("Like")
        pick("Play next")
        pick("Add to queue")
        pick("Listen later")
        pick("Remove from Listen later")
        keep("Playlist, a song's options tried")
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
        tap(app.buttons["Library tools"].firstMatch, "Library tools")
        let hidden = row("Hidden")
        reach(hidden)
        tap(hidden, "Hidden")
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
        choose("New playlist", from: app.buttons["Add"].firstMatch)
        answer("Fresh", "Create")
        expect(app.navigationBars["Fresh"], "the new playlist opens")
        expect(app.staticTexts["Choose Add to playlist from a song’s menu."].firstMatch, "an empty playlist says what to do")
        keep("Playlist, empty")
        back()
        tap(app.buttons["Playlists"].firstMatch, "Playlists")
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
        choose("Rename", from: app.navigationBars.buttons["Folder"].firstMatch)
        answer("Gym", "Rename")
        expect(app.navigationBars["Gym"], "the folder has its new name")
        choose("Remove folder", from: app.navigationBars.buttons["Folder"].firstMatch)
        expectGone(row("Gym"), "the folder is gone")

        tap(app.buttons["Artists"].firstMatch, "Artists")
        let artist = row("Mira Vale")
        artist.press(forDuration: 1.2)
        tap(app.buttons["Pin to Library"].firstMatch, "Pin to Library")
        Thread.sleep(forTimeInterval: 1)
        artist.press(forDuration: 1.2)
        tap(app.buttons["Unfollow"].firstMatch, "Unfollow")
        tap(app.buttons["Playlists"].firstMatch, "Playlists")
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
        let menu = app.buttons["Sort, filter and more"].firstMatch
        for option in ["Title", "Artist", "Most played", "Recently liked", "Not played yet"] { choose(option, from: menu) }
        keep("Liked songs, not played yet")
        choose("Not played yet", from: menu)
        choose("Select songs", from: menu)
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
        tap(app.buttons["Library tools"].firstMatch, "Library tools")
        tap(button(containing: "Your stats"), "Your stats")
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
        for option in ["15 minutes", "Add 10 minutes", "After 3 songs", "One more song"] {
            choose(option, from: sleep)
            wait(for: [expectation(for: NSPredicate(format: "value == 'On'"), evaluatedWith: sleep)], timeout: 5)
        }
        keep("Player, sleep timer on")
        choose("Turn off", from: sleep)
        wait(for: [expectation(for: NSPredicate(format: "value == 'Off'"), evaluatedWith: sleep)], timeout: 5)

        tap(app.buttons["More"].firstMatch, "More")
        let speed = row("Speed: ")
        _ = app.navigationBars["Song options"].waitForExistence(timeout: 5)
        reach(speed)
        tap(speed, "Speed")
        keep("Player, speeds")
        tap(app.buttons.matching(NSPredicate(format: "label BEGINSWITH '1.5'")).firstMatch, "1.5 times")
        expect(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Speed: 1.5'")).firstMatch, "the speed is kept")
        tap(row("Private session"), "Private session")
        expect(row("End private session"), "the private session is on")
        keep("Player options, private session on")
        tap(row("End private session"), "End private session")
        tap(app.buttons["Done"].firstMatch, "Done")
    }

    func testBookmarksAndSearches() {
        openLibrary()
        tap(app.buttons["Library tools"].firstMatch, "Library tools")
        let bookmarks = row("Bookmarks")
        reach(bookmarks)
        tap(bookmarks, "Bookmarks")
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
        tap(app.buttons["Settings"].firstMatch, "Settings")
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
