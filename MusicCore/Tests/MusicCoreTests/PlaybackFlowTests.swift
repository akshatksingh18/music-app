import Foundation
import XCTest
@testable import MusicCore

/// Counting a play, Previous / Shuffle / Repeat all in phone lists, saved and recent lists, and
/// library search (synthetic data).
final class PlaybackFlowTests: XCTestCase {
    private func song(_ id: String, artist: String = "Mira", album: String = "") -> MediaItem {
        MediaItem(kind: .song, title: "Song \(id)", artist: artist, album: album, videoId: id, duration: 180)
    }

    func testAPlayCountsAfterThirtySecondsOrHalfAShortSong() {
        XCTAssertEqual(ListenRule.threshold(duration: 200), 30)
        XCTAssertEqual(ListenRule.threshold(duration: 40), 20)
        XCTAssertEqual(ListenRule.threshold(duration: 0), 30, "unknown length")
        XCTAssertFalse(ListenRule.counts(position: 12, duration: 200))
        XCTAssertTrue(ListenRule.counts(position: 30, duration: 200))
        XCTAssertTrue(ListenRule.counts(position: 21, duration: 40))
    }

    func testPreviousInAPhoneListGoesBackAndNextReturns() {
        var upNext = UpNext()
        upNext.startContext([song("b"), song("c")], name: "Liked songs", first: song("a"))
        XCTAssertTrue(upNext.isPhoneList)
        XCTAssertEqual(upNext.fullContext.compactMap(\.videoId), ["a", "b", "c"])
        XCTAssertNil(upNext.stepBack(), "nothing before the first song")

        upNext.nowPlaying(song("a"))
        upNext.started("b")
        upNext.nowPlaying(song("b"))
        XCTAssertEqual(upNext.previous.compactMap(\.videoId), ["a"])

        let back = upNext.stepBack()
        XCTAssertEqual(back?.videoId, "a")
        XCTAssertEqual(upNext.context.compactMap(\.videoId), ["b", "c"], "b is next again")
        upNext.nowPlaying(song("a"))
        XCTAssertEqual(upNext.previous, [], "going back does not stack the song left")
        XCTAssertEqual(upNext.next?.videoId, "b")
    }

    func testPreviousIsLeftToThePageOutsidePhoneLists() {
        var upNext = UpNext()
        upNext.nowPlaying(song("a"))
        upNext.nowPlaying(song("b"))
        XCTAssertEqual(upNext.previous, [])
        XCTAssertNil(upNext.stepBack())
        upNext.startContext([song("y")], name: "Mix", first: song("x"))
        upNext.endContext()
        XCTAssertFalse(upNext.isPhoneList)
        XCTAssertEqual(upNext.fullContext, [])
    }

    func testShuffleKeepsTheSameSongsAndRepeatAllRefillsTheList() {
        var upNext = UpNext()
        let rest = (1...20).map { song("s\($0)") }
        upNext.startContext(rest, name: "Runs", first: song("s0"))
        upNext.shuffleContext()
        XCTAssertEqual(Set(upNext.context.compactMap(\.videoId)), Set(rest.compactMap(\.videoId)))

        XCTAssertFalse(upNext.loopIfFinished(), "still songs left")
        var short = UpNext()
        short.startContext([song("b")], name: "Two", first: song("a"))
        short.started("b")
        XCTAssertTrue(short.context.isEmpty)
        XCTAssertTrue(short.loopIfFinished())
        XCTAssertEqual(short.context.compactMap(\.videoId), ["a", "b"])
        var empty = UpNext()
        XCTAssertFalse(empty.loopIfFinished())
    }

    func testSavedAndRecentLists() {
        var library = LocalLibrary()
        let album = MediaItem(kind: .album, title: "Lune", browseId: "MPREb_lune")
        XCTAssertTrue(library.toggleSaved(album))
        XCTAssertTrue(library.isSaved(album))
        XCTAssertFalse(library.toggleSaved(album))
        XCTAssertFalse(library.isSaved(album))

        let playlistId = library.createPlaylist(named: "Runs", at: Date())
        let phone = MediaItem(kind: .playlist, title: "Runs", browseId: LocalLibrary.phoneListId(playlistId))
        let liked = MediaItem(kind: .playlist, title: "Liked songs", browseId: LocalLibrary.likedListId)
        library.noteList(album)
        library.noteList(phone)
        library.noteList(liked)
        library.noteList(album)
        XCTAssertEqual(library.recentLists.map(\.title), ["Lune", "Liked songs", "Runs"], "newest first, each once")
        library.deletePlaylist(playlistId)
        XCTAssertEqual(library.jumpBackIn.map(\.title), ["Lune", "Liked songs"], "a deleted playlist drops out")

        for index in 0..<20 { library.noteList(MediaItem(kind: .album, title: "A\(index)", browseId: "MPREb_\(index)")) }
        XCTAssertEqual(library.recentLists.count, LocalLibrary.recentListLimit)
    }

    func testLibrarySearchFindsPhoneSongsAndPlaylists() {
        var library = LocalLibrary()
        library.liked = [song("a", artist: "Mira"), song("b", artist: "Lune")]
        library.createPlaylist(named: "Morning runs", items: [song("c", album: "Mira Live"), song("a")], at: Date())
        library.history = [Play(item: song("d", artist: "mira"), at: Date())]
        XCTAssertEqual(library.songs(matching: "mira").compactMap(\.videoId), ["a", "c", "d"])
        XCTAssertEqual(library.songs(matching: "mira", limit: 2).count, 2)
        XCTAssertEqual(library.songs(matching: "  "), [])
        XCTAssertEqual(library.playlists(matching: "RUN").map(\.name), ["Morning runs"])
    }

    /// The full player's peek: queued songs, then the phone list's, three at most.
    func testUpcomingPeek() {
        var upNext = UpNext()
        XCTAssertEqual(upNext.upcoming(3), [])
        upNext.startContext([song("c1"), song("c2"), song("c3")], name: "Liked songs")
        upNext.add(song("q1"))
        XCTAssertEqual(upNext.upcoming(3).compactMap(\.videoId), ["q1", "c1", "c2"])
        XCTAssertEqual(upNext.upcoming(1).compactMap(\.videoId), ["q1"])
        XCTAssertEqual(upNext.upcoming(0), [])
    }
}
