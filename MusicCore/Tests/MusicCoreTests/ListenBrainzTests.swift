import Foundation
import XCTest
@testable import MusicCore

/// Scrobbling: when a song counts, what is sent and how the queue keeps listens.
final class ListenBrainzTests: XCTestCase {
    private let song = MediaItem(kind: .song, title: "Synthetic Song", artist: "Test Artist", album: "Test Album",
                                 videoId: "synthetic1", duration: 300)

    func testHalfTheSongOrFourMinutesOverThirtySeconds() {
        XCTAssertFalse(ScrobbleRule.counts(position: 20, duration: 30), "30 s or less never counts")
        XCTAssertFalse(ScrobbleRule.counts(position: 89, duration: 180))
        XCTAssertTrue(ScrobbleRule.counts(position: 90, duration: 180))
        XCTAssertTrue(ScrobbleRule.counts(position: 240, duration: 3600), "four minutes of a long mix")
        XCTAssertFalse(ScrobbleRule.counts(position: 300, duration: 0), "unknown length")
    }

    func testTheSubmissionCarriesTheSongAndWhenItStarted() throws {
        let one = Scrobble(item: song, listenedAt: Date(timeIntervalSince1970: 1_700_000_000))
        let body = try XCTUnwrap(JSONSerialization.jsonObject(with: ListenBrainz.submitBody([one], client: "1.0")) as? [String: Any])
        XCTAssertEqual(body["listen_type"] as? String, "single")
        let listen = try XCTUnwrap((body["payload"] as? [[String: Any]])?.first)
        XCTAssertEqual(listen["listened_at"] as? Int, 1_700_000_000)
        let metadata = try XCTUnwrap(listen["track_metadata"] as? [String: Any])
        XCTAssertEqual(metadata["track_name"] as? String, "Synthetic Song")
        XCTAssertEqual(metadata["artist_name"] as? String, "Test Artist")
        XCTAssertEqual(metadata["release_name"] as? String, "Test Album")
        let info = try XCTUnwrap(metadata["additional_info"] as? [String: Any])
        XCTAssertEqual(info["duration_ms"] as? Int, 300_000)
        XCTAssertEqual(info["origin_url"] as? String, "https://music.youtube.com/watch?v=synthetic1")

        let two = try XCTUnwrap(JSONSerialization.jsonObject(with: ListenBrainz.submitBody([one, one], client: "1.0")) as? [String: Any])
        XCTAssertEqual(two["listen_type"] as? String, "import")
        let now = try XCTUnwrap(ListenBrainz.playingNowBody(song, client: "1.0"))
        let playing = try XCTUnwrap(JSONSerialization.jsonObject(with: now) as? [String: Any])
        XCTAssertEqual(playing["listen_type"] as? String, "playing_now")
        XCTAssertNil((playing["payload"] as? [[String: Any]])?.first?["listened_at"])
        XCTAssertNil(try ListenBrainz.playingNowBody(MediaItem(kind: .song, title: "No artist"), client: "1.0"))
        XCTAssertEqual(ListenBrainz.authorization(token: " abc \n"), "Token abc")
    }

    func testTheQueueKeepsListensInOrderOnceEachWithinItsLimit() {
        var queue = ScrobbleQueue()
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        queue.add(Scrobble(item: song, listenedAt: start))
        queue.add(Scrobble(item: song, listenedAt: start.addingTimeInterval(5)))
        queue.add(Scrobble(item: MediaItem(kind: .song, title: "", artist: "Nobody"), listenedAt: start))
        XCTAssertEqual(queue.pending.count, 1, "the same play twice, and a song without a title, are left out")
        for index in 1...(ScrobbleQueue.limit + 10) {
            queue.add(Scrobble(item: song, listenedAt: start.addingTimeInterval(Double(index) * 400)))
        }
        XCTAssertEqual(queue.pending.count, ScrobbleQueue.limit)
        let batch = queue.nextBatch
        XCTAssertEqual(batch.count, ScrobbleQueue.batchSize)
        queue.remove(batch)
        XCTAssertEqual(queue.pending.count, ScrobbleQueue.limit - ScrobbleQueue.batchSize)
        XCTAssertFalse(queue.pending.contains(batch[0]))
        let saved = try? JSONDecoder().decode(ScrobbleQueue.self, from: JSONEncoder().encode(queue))
        XCTAssertEqual(saved, queue)
    }

    func testAQueueReadLateKeepsItsListensAheadOfNewOnes() {
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        var saved = ScrobbleQueue()
        saved.add(Scrobble(item: song, listenedAt: start))
        var meanwhile = ScrobbleQueue()
        meanwhile.add(Scrobble(item: song, listenedAt: start.addingTimeInterval(5)))
        meanwhile.add(Scrobble(item: song, listenedAt: start.addingTimeInterval(900)))
        let recovered = meanwhile.recovered(saved)
        XCTAssertEqual(recovered.pending.map(\.listenedAt), [start, start.addingTimeInterval(900)],
                       "the same play twice is kept once, the saved one first")
        XCTAssertEqual(ScrobbleQueue().recovered(saved), saved)
    }

    func testARefusedBatchIsTriedOneAtATimeAndOnlyTheBadListenIsLost() {
        var queue = ScrobbleQueue()
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        for index in 0..<5 { queue.add(Scrobble(item: song, listenedAt: start.addingTimeInterval(Double(index) * 400))) }
        let batch = queue.nextBatch
        XCTAssertEqual(batch.count, 5)
        XCTAssertEqual(queue.refused(batch), 0, "nothing is lost while the batch is split")
        XCTAssertEqual(queue.pending.count, 5)
        XCTAssertEqual(queue.nextBatch, [batch[0]])
        queue.remove(queue.nextBatch)
        XCTAssertEqual(queue.refused(queue.nextBatch), 1, "a single refused listen leaves")
        XCTAssertEqual(queue.pending, Array(batch[2...]))
        let saved = try? JSONDecoder().decode(ScrobbleQueue.self, from: JSONEncoder().encode(queue))
        XCTAssertEqual(saved, queue, "the split carries over a restart")
        queue.remove(queue.nextBatch)
        queue.remove(queue.nextBatch)
        queue.remove(queue.nextBatch)
        XCTAssertTrue(queue.pending.isEmpty)
        XCTAssertEqual(queue.singles, 0)
        for index in 0..<3 { queue.add(Scrobble(item: song, listenedAt: start.addingTimeInterval(Double(index + 10) * 400))) }
        XCTAssertEqual(queue.nextBatch.count, 3, "new listens go in batches again")
        queue.refused(queue.nextBatch)
        for index in 0..<ScrobbleQueue.limit { queue.add(Scrobble(item: song, listenedAt: start.addingTimeInterval(Double(index + 20) * 400))) }
        XCTAssertEqual(queue.singles, 0, "listens dropped past the limit leave the split too")
    }

    func testAnswersAreRead() {
        XCTAssertEqual(ListenBrainz.userName(validation: Data(#"{"code": 200, "valid": true, "user_name": "tester"}"#.utf8)), "tester")
        XCTAssertNil(ListenBrainz.userName(validation: Data(#"{"code": 200, "valid": false}"#.utf8)))
        XCTAssertEqual(ListenBrainz.outcome(status: 200), .sent)
        XCTAssertEqual(ListenBrainz.outcome(status: 401), .tokenRejected)
        XCTAssertEqual(ListenBrainz.outcome(status: 400), .dropped)
        XCTAssertEqual(ListenBrainz.outcome(status: 429), .retryLater)
        XCTAssertEqual(ListenBrainz.outcome(status: 503), .retryLater)
    }
}
