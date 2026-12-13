import Foundation

/// One finished listen waiting to go to ListenBrainz.
public struct Scrobble: Codable, Equatable, Sendable {
    public var title: String
    public var artist: String
    public var album: String
    public var duration: TimeInterval?
    public var videoId: String?
    /// When it started playing.
    public var listenedAt: Date

    public init(item: MediaItem, listenedAt: Date) {
        title = item.title
        artist = item.artist
        album = item.album
        duration = item.duration
        videoId = item.videoId
        self.listenedAt = listenedAt
    }
}

/// The scrobbling rule ListenBrainz and Last.fm share: a song over 30 s counts once half of
/// it, or four minutes, has played.
public enum ScrobbleRule {
    public static let shortest: TimeInterval = 30
    public static let enough: TimeInterval = 240

    public static func counts(position: TimeInterval, duration: TimeInterval) -> Bool {
        duration > shortest && position >= min(duration / 2, enough)
    }
}

/// Listens kept on the phone until ListenBrainz takes them (no connection, a server error).
public struct ScrobbleQueue: Codable, Equatable, Sendable {
    public static let limit = 1000
    public static let batchSize = 100

    public private(set) var pending: [Scrobble] = []
    /// The oldest listens to send one at a time: ListenBrainz refuses a whole request over one
    /// bad listen, so a refused batch is tried again singly and only the bad one is lost.
    public private(set) var singles = 0

    public init() {}

    private enum CodingKeys: String, CodingKey { case pending, singles }

    /// Read entry by entry: a damaged listen drops alone, the rest still send.
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        pending = try container.lossyArray(of: Scrobble.self, forKey: .pending)
        singles = min(try container.decodeIfPresent(Int.self, forKey: .singles) ?? 0, pending.count)
    }

    /// Adds a listen (a song without a title or artist cannot be sent); the oldest go past the limit.
    public mutating func add(_ scrobble: Scrobble) {
        guard !scrobble.title.isEmpty, !scrobble.artist.isEmpty else { return }
        if pending.contains(where: { $0.videoId == scrobble.videoId && $0.title == scrobble.title
            && abs($0.listenedAt.timeIntervalSince(scrobble.listenedAt)) < 30 }) { return }
        pending.append(scrobble)
        if pending.count > Self.limit {
            let over = pending.count - Self.limit
            pending.removeFirst(over)
            singles = max(0, singles - over)
        }
    }

    /// The oldest listens, as many as one request takes (one while `singles` are left).
    public var nextBatch: [Scrobble] { Array(pending.prefix(singles > 0 ? 1 : Self.batchSize)) }

    /// A batch ListenBrainz took leaves the queue.
    public mutating func remove(_ batch: [Scrobble]) {
        let before = pending.count
        if !batch.isEmpty, Array(pending.prefix(batch.count)) == batch {
            pending.removeFirst(batch.count)
        } else {
            pending.removeAll { batch.contains($0) }
        }
        singles = max(0, min(singles - (before - pending.count), pending.count))
    }

    /// ListenBrainz refused a batch for good. Several listens are tried again one at a time;
    /// a single one leaves the queue. Returns how many listens were lost.
    @discardableResult
    public mutating func refused(_ batch: [Scrobble]) -> Int {
        guard batch.count > 1 else {
            remove(batch)
            return batch.count
        }
        singles = max(singles, min(batch.count, pending.count))
        return 0
    }

    public mutating func removeAll() {
        pending.removeAll()
        singles = 0
    }

    /// The saved queue read late (launch read none) with the listens added since after it.
    public func recovered(_ saved: ScrobbleQueue) -> ScrobbleQueue {
        var result = saved
        for scrobble in pending { result.add(scrobble) }
        return result
    }
}

/// ListenBrainz's API (api.listenbrainz.org): the requests and how to read the answers. The
/// user token goes in the Authorization header, never in a URL.
public enum ListenBrainz {
    public static let host = "api.listenbrainz.org"
    public static let submitURL = URL(string: "https://api.listenbrainz.org/1/submit-listens")!
    public static let validateURL = URL(string: "https://api.listenbrainz.org/1/validate-token")!

    public static func authorization(token: String) -> String {
        "Token " + token.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// One listen as `single`, several as `import`.
    public static func submitBody(_ scrobbles: [Scrobble], client: String) throws -> Data {
        let payload = scrobbles.map { scrobble -> [String: Any] in
            ["listened_at": Int(scrobble.listenedAt.timeIntervalSince1970),
             "track_metadata": metadata(title: scrobble.title, artist: scrobble.artist, album: scrobble.album,
                                        duration: scrobble.duration, videoId: scrobble.videoId, client: client)]
        }
        let body: [String: Any] = ["listen_type": scrobbles.count == 1 ? "single" : "import", "payload": payload]
        return try JSONSerialization.data(withJSONObject: body, options: [.sortedKeys])
    }

    /// The song now playing (shown on the profile, not kept as a listen).
    public static func playingNowBody(_ item: MediaItem, client: String) throws -> Data? {
        guard !item.title.isEmpty, !item.artist.isEmpty else { return nil }
        let body: [String: Any] = [
            "listen_type": "playing_now",
            "payload": [["track_metadata": metadata(title: item.title, artist: item.artist, album: item.album,
                                                    duration: item.duration, videoId: item.videoId, client: client)]],
        ]
        return try JSONSerialization.data(withJSONObject: body, options: [.sortedKeys])
    }

    private static func metadata(title: String, artist: String, album: String, duration: TimeInterval?,
                                 videoId: String?, client: String) -> [String: Any] {
        var info: [String: Any] = [
            "media_player": "Music App",
            "submission_client": "Music App",
            "submission_client_version": client,
            "music_service": "music.youtube.com",
        ]
        if let duration, duration > 0 { info["duration_ms"] = Int((duration * 1000).rounded()) }
        if let videoId { info["origin_url"] = "https://music.youtube.com/watch?v=" + videoId }
        var metadata: [String: Any] = ["artist_name": artist, "track_name": title, "additional_info": info]
        if !album.isEmpty { metadata["release_name"] = album }
        return metadata
    }

    /// The account name, when the token is valid.
    public static func userName(validation data: Data) -> String? {
        guard let object = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              object["valid"] as? Bool == true else { return nil }
        return object["user_name"] as? String
    }

    public enum Outcome: Equatable, Sendable {
        /// Taken: the batch leaves the queue.
        case sent
        /// Refused for good (bad data): the batch leaves the queue so the rest can go.
        case dropped
        /// The token no longer works: sending stops until it is replaced.
        case tokenRejected
        /// Busy, rate-limited or down: the queue waits for the next try.
        case retryLater
    }

    public static func outcome(status: Int) -> Outcome {
        switch status {
        case 200: return .sent
        case 401, 403: return .tokenRejected
        case 400, 413: return .dropped
        default: return .retryLater
        }
    }
}
