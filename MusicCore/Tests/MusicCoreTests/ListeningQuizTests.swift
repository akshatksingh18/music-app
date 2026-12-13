import Foundation
import XCTest
@testable import MusicCore

/// Your stats → Quiz: questions from your own plays, asked only when the answer is clear.
final class ListeningQuizTests: XCTestCase {
    private func song(_ title: String, _ artist: String) -> MediaItem {
        MediaItem(kind: .song, title: title, artist: artist, videoId: title)
    }

    private func stats(songPlays: [Int], artistPlays: [Int], minutes: Int) -> ListeningStats {
        var stats = ListeningStats()
        stats.topSongs = songPlays.enumerated().map { SongPlays(item: song("Song \($0.offset)", "A"), plays: $0.element) }
        stats.topArtists = artistPlays.enumerated().map {
            ArtistPlays(name: "Artist \($0.offset)", plays: $0.element, sample: song("x", "Artist \($0.offset)"))
        }
        stats.minutes = minutes
        stats.plays = songPlays.reduce(0, +)
        return stats
    }

    func testAQuizAsksTopSongTopArtistAHeadToHeadAndMinutes() {
        var generator = DailyShuffle(seed: 7)
        let quiz = ListeningQuiz.questions(
            stats: stats(songPlays: [9, 6, 4, 2, 1], artistPlays: [12, 5, 3, 1], minutes: 304), period: "30 days",
            using: &generator
        )
        XCTAssertEqual(quiz.count, 4, "no albums, so no album question")
        XCTAssertEqual(quiz.map(\.id), [0, 1, 2, 3])
        XCTAssertEqual(quiz[0].choices[quiz[0].answer], "Song 0 · A")
        XCTAssertEqual(quiz[0].choices.count, 4)
        XCTAssertEqual(quiz[0].fact, "Song 0 · A: 9 plays.")
        XCTAssertEqual(quiz[1].choices[quiz[1].answer], "Artist 0")
        XCTAssertEqual(quiz[2].choices.count, 2)
        XCTAssertFalse(quiz[2].choices.contains("Song 0 · A"), "the top song is asked already")
        XCTAssertEqual(quiz[3].choices[quiz[3].answer], "300 minutes")
        XCTAssertEqual(Set(quiz[3].choices), ["150 minutes", "300 minutes", "450 minutes", "600 minutes"])
        for question in quiz { XCTAssertEqual(Set(question.choices).count, question.choices.count) }
    }

    func testTiesAndTooLittleListeningAskNothing() {
        var generator = DailyShuffle(seed: 1)
        let tied = ListeningQuiz.questions(
            stats: stats(songPlays: [3, 3, 3, 3], artistPlays: [4, 4, 1, 1], minutes: 20), period: "7 days",
            using: &generator
        )
        XCTAssertTrue(tied.isEmpty, "a tie for first, equal plays and under 30 minutes")
        XCTAssertTrue(ListeningQuiz.questions(stats: ListeningStats(), period: "7 days").isEmpty)
    }
}
