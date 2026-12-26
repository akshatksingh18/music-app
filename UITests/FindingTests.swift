import XCTest

/// Getting back to the song playing in a long list, a radio from several artists, and lyrics
/// searched, hidden and shown again.
final class FindingTests: ScreenCase {
    func testGoingToTheSongPlaying() {
        openPlaylist()
        returns(to: "Glass Harbour", in: "the playlist")
        back()
        openLibrary()
        tap(button(containing: "Liked songs"), "Liked songs")
        returns(to: "Glass Harbour", in: "liked songs")
    }

    private func returns(to song: String, in list: String) {
        let jump = app.buttons["Go to the song playing"].firstMatch
        expect(app.staticTexts[song].firstMatch, "\(list) opens")
        for _ in 0..<4 where !jump.exists { app.swipeUp(velocity: .fast); Thread.sleep(forTimeInterval: 0.8) }
        keep("Song playing out of sight, \(list)")
        tap(jump, "Go to the song playing")
        expectGone(jump, "the button leaves once the song shows, \(list)")
        let row = app.buttons["More for \(song)"].firstMatch
        expect(row, "the song playing is on the screen, \(list)")
        XCTAssertTrue(row.isHittable && row.frame.minY > 100 && row.frame.maxY < miniPlayer.frame.minY, "\(song) shows in \(list)")
        keep("Back at the song playing, \(list)")
    }

    func testRadioFromArtists() {
        tap(app.buttons["Create"].firstMatch, "Create")
        tap(button(containing: "Radio from artists"), "Radio from artists")
        expect(app.navigationBars["Radio from artists"].firstMatch, "the artists open")
        XCTAssertFalse(app.buttons["Pick up to four artists"].firstMatch.isEnabled, "nothing to start yet")
        for artist in ["Mira Vale", "Paper Lanterns", "The Slow Tides", "Juno Park"] { tap(app.buttons[artist].firstMatch, artist) }
        XCTAssertFalse(app.buttons["Orchid Avenue"].firstMatch.isEnabled, "four at most")
        XCTAssertFalse(app.buttons["Copper Fields"].firstMatch.exists, "a hidden artist is left out")
        XCTAssertTrue(app.buttons["Start radio"].firstMatch.isEnabled)
        keep("Radio from artists, four picked")
        tap(app.buttons["Juno Park"].firstMatch, "Juno Park, again")
        XCTAssertTrue(app.buttons["Orchid Avenue"].firstMatch.isEnabled, "one fewer leaves room")
        tap(app.buttons["Close"].firstMatch, "Close")
    }

    func testLyricsSearchedAndHidden() {
        app.terminate()
        app.launchArguments = ["-demo", "-demolyrics"]
        app.launch()
        openLibrary()
        tap(app.buttons["Search your library"].firstMatch, "Search your library")
        let field = app.searchFields.firstMatch
        tap(field, "the search field")
        field.typeText("count the boats\n")
        expect(app.staticTexts["Glass Harbour"].firstMatch, "words from the lyrics find the song")
        expect(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'till morning'")).firstMatch, "with the line they are in")
        keep("Library search, in the lyrics")

        tap(miniPlayer, "mini player")
        let show = button(containing: "Show lyrics")
        reach(show)
        tap(show, "Show lyrics")
        choose("Wrong lyrics: hide them", from: app.buttons["Lyrics options"].firstMatch)
        let again = app.buttons["Show them again"].firstMatch
        expect(again, "the card says the lyrics are hidden")
        keep("Lyrics hidden")
        tap(again, "Show them again")
        expect(button(containing: "Show lyrics"), "the lyrics are back")
    }
}
