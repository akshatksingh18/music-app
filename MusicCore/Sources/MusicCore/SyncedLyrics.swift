import Foundation

/// One timed line of lyrics.
public struct LyricLine: Hashable, Sendable, Identifiable {
    public var time: TimeInterval
    public var text: String
    /// Position in the song's lines, so repeated lines stay distinct.
    public var index: Int

    public init(time: TimeInterval, text: String, index: Int) {
        self.time = time
        self.text = text
        self.index = index
    }

    public var id: Int { index }
}

/// Lyrics with a start time per line, from an LRC text.
public struct SyncedLyrics: Hashable, Sendable {
    public var lines: [LyricLine]

    public init(lines: [LyricLine]) {
        self.lines = lines
    }

    /// Reads LRC: `[mm:ss.xx] text` lines, several stamps on one line, an `[offset:±ms]` tag;
    /// other tags and unstamped lines are skipped. Nil when no line has a time.
    public init?(lrc: String) {
        var offset: TimeInterval = 0
        var stamped: [(TimeInterval, String)] = []
        for raw in lrc.components(separatedBy: .newlines) {
            var rest = Substring(raw.trimmingCharacters(in: .whitespaces))
            var times: [TimeInterval] = []
            while rest.hasPrefix("["), let close = rest.firstIndex(of: "]") {
                let tag = rest[rest.index(after: rest.startIndex)..<close]
                if let time = Self.time(tag) {
                    times.append(time)
                } else if tag.lowercased().hasPrefix("offset:"), let value = Double(tag.dropFirst(7).trimmingCharacters(in: .whitespaces)) {
                    offset = value / 1000
                }
                rest = rest[rest.index(after: close)...]
            }
            let text = rest.trimmingCharacters(in: .whitespaces)
            for time in times { stamped.append((time, text)) }
        }
        guard !stamped.isEmpty else { return nil }
        // A positive offset shows lines earlier.
        lines = stamped.enumerated()
            .sorted { $0.element.0 != $1.element.0 ? $0.element.0 < $1.element.0 : $0.offset < $1.offset }
            .enumerated()
            .map { LyricLine(time: max($0.element.element.0 - offset, 0), text: $0.element.element.1, index: $0.offset) }
    }

    /// The line being sung at `position`: the last one that has started, nil before the first.
    public func lineIndex(at position: TimeInterval) -> Int? {
        var low = 0
        var high = lines.count - 1
        var found: Int?
        while low <= high {
            let middle = (low + high) / 2
            if lines[middle].time <= position {
                found = middle
                low = middle + 1
            } else {
                high = middle - 1
            }
        }
        return found
    }

    /// "mm:ss", "mm:ss.xx" or "mm:ss:xx" as seconds.
    static func time(_ tag: Substring) -> TimeInterval? {
        let parts = tag.split(separator: ":", omittingEmptySubsequences: false)
        guard parts.count == 2 || parts.count == 3, let minutes = Int(parts[0]), minutes >= 0 else { return nil }
        var seconds: Double
        if parts.count == 3 {
            guard let whole = Double(parts[1]), let fraction = Double("0." + parts[2]) else { return nil }
            seconds = whole + fraction
        } else {
            guard let value = Double(parts[1]) else { return nil }
            seconds = value
        }
        guard seconds >= 0, seconds < 60 else { return nil }
        return Double(minutes) * 60 + seconds
    }
}

/// One entry from LRCLIB (lrclib.net), the free lyrics database: plain and LRC-timed lyrics.
public struct LRCLIBRecord: Decodable, Hashable, Sendable {
    public var trackName: String?
    public var artistName: String?
    public var albumName: String?
    public var duration: Double?
    public var instrumental: Bool?
    public var plainLyrics: String?
    public var syncedLyrics: String?

    public init(
        trackName: String? = nil, artistName: String? = nil, albumName: String? = nil, duration: Double? = nil,
        instrumental: Bool? = nil, plainLyrics: String? = nil, syncedLyrics: String? = nil
    ) {
        self.trackName = trackName
        self.artistName = artistName
        self.albumName = albumName
        self.duration = duration
        self.instrumental = instrumental
        self.plainLyrics = plainLyrics
        self.syncedLyrics = syncedLyrics
    }

    public var hasSynced: Bool { !(syncedLyrics ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    public var hasPlain: Bool { !(plainLyrics ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
}

/// Building LRCLIB requests from a song and choosing among its answers. Only the song's title,
/// artist, album and length are sent.
public enum LRCLIB {
    public static let base = "https://lrclib.net/api"
    /// Songs whose length differs by more than this are another recording.
    public static let durationTolerance: TimeInterval = 4

    /// The exact-match request (`/api/get`).
    public static func getURL(title: String, artist: String, album: String, duration: TimeInterval?) -> URL? {
        var parts = URLComponents(string: base + "/get")
        var query = [
            URLQueryItem(name: "track_name", value: cleanTitle(title)),
            URLQueryItem(name: "artist_name", value: primaryArtist(artist)),
        ]
        if !album.isEmpty { query.append(URLQueryItem(name: "album_name", value: album)) }
        if let duration, duration > 0 { query.append(URLQueryItem(name: "duration", value: String(Int(duration.rounded())))) }
        parts?.queryItems = query
        return parts?.url
    }

    /// The fallback search (`/api/search`).
    public static func searchURL(title: String, artist: String) -> URL? {
        var parts = URLComponents(string: base + "/search")
        parts?.queryItems = [
            URLQueryItem(name: "track_name", value: cleanTitle(title)),
            URLQueryItem(name: "artist_name", value: primaryArtist(artist)),
        ]
        return parts?.url
    }

    /// The best search result: timed lyrics first, then the closest length within tolerance.
    public static func best(_ records: [LRCLIBRecord], duration: TimeInterval?) -> LRCLIBRecord? {
        let usable = records.filter { record in
            guard record.hasSynced || record.hasPlain || record.instrumental == true else { return false }
            guard let duration, duration > 0, let length = record.duration else { return true }
            return abs(length - duration) <= durationTolerance
        }
        return usable.enumerated().min { lhs, rhs in
            let left = rank(lhs.element, duration), right = rank(rhs.element, duration)
            return left != right ? left < right : lhs.offset < rhs.offset
        }?.element
    }

    static func rank(_ record: LRCLIBRecord, _ duration: TimeInterval?) -> Double {
        let gap = duration.flatMap { wanted in record.duration.map { abs($0 - wanted) } } ?? 0
        return (record.hasSynced ? 0 : 100) + gap
    }

    /// A video title without "(Official Video)", "[Lyrics]", "- Remastered 2011" and the like.
    public static func cleanTitle(_ title: String) -> String {
        var text = title
        let noise = #"(?i)\s*[\(\[][^\)\]]*(official|video|audio|lyric|visuali[sz]er|remaster|hd|4k|mv|explicit|clean)[^\)\]]*[\)\]]"#
        text = text.replacingOccurrences(of: noise, with: "", options: .regularExpression)
        text = text.replacingOccurrences(of: #"(?i)\s+-\s+.*remaster.*$"#, with: "", options: .regularExpression)
        return text.trimmingCharacters(in: .whitespaces)
    }

    /// The first artist of "A & B", "A, B" or "A feat. B".
    public static func primaryArtist(_ artist: String) -> String {
        let separators = [" & ", ", ", " feat. ", " ft. "]
        var first = artist
        for separator in separators {
            if let range = first.range(of: separator, options: .caseInsensitive) { first = String(first[..<range.lowerBound]) }
        }
        return first.trimmingCharacters(in: .whitespaces)
    }
}
