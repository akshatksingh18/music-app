import Foundation

/// A word of a line with its own start time (enhanced LRC `<mm:ss.xx>` stamps).
public struct LyricWord: Hashable, Sendable, Codable {
    public var time: TimeInterval
    public var text: String

    public init(time: TimeInterval, text: String) {
        self.time = time
        self.text = text
    }
}

/// One timed line of lyrics.
public struct LyricLine: Hashable, Sendable, Identifiable, Codable {
    public var time: TimeInterval
    public var text: String
    /// Position in the song's lines, so repeated lines stay distinct.
    public var index: Int
    /// Word timings, when the lyrics have them; empty otherwise.
    public var words: [LyricWord]

    public init(time: TimeInterval, text: String, index: Int, words: [LyricWord] = []) {
        self.time = time
        self.text = text
        self.index = index
        self.words = words
    }

    public var id: Int { index }
}

/// Lyrics with a start time per line, from an LRC text.
public struct SyncedLyrics: Hashable, Sendable, Codable {
    /// Lines without word timings fill in at this pace at most (seconds per character), so a
    /// line before a long instrumental gap does not crawl.
    public static let secondsPerCharacter: TimeInterval = 0.09

    public var lines: [LyricLine]

    public init(lines: [LyricLine]) {
        self.lines = lines
    }

    /// Reads LRC: `[mm:ss.xx] text` lines, several stamps on one line, an `[offset:±ms]` tag, and
    /// enhanced `<mm:ss.xx>` word stamps; other tags and unstamped lines are skipped. Nil when no
    /// line has a time.
    public init?(lrc: String) {
        var offset: TimeInterval = 0
        var stamped: [(TimeInterval, String, [LyricWord])] = []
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
            let (text, words) = Self.words(in: rest)
            for time in times { stamped.append((time, text, words)) }
        }
        guard !stamped.isEmpty else { return nil }
        // A positive offset shows lines earlier.
        lines = stamped.enumerated()
            .sorted { $0.element.0 != $1.element.0 ? $0.element.0 < $1.element.0 : $0.offset < $1.offset }
            .enumerated()
            .map { entry in
                let (time, text, words) = entry.element.element
                return LyricLine(
                    time: max(time - offset, 0), text: text, index: entry.offset,
                    words: words.map { LyricWord(time: max($0.time - offset, 0), text: $0.text) })
            }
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

    /// How much of line `index` has been sung at `position`, from 0 to 1, by characters: from
    /// its word stamps when it has them, else spread evenly until the next line (no slower than
    /// `secondsPerCharacter`).
    public func progress(ofLine index: Int, at position: TimeInterval) -> Double {
        guard lines.indices.contains(index) else { return 0 }
        let line = lines[index]
        guard position > line.time else { return 0 }
        let next = lines.indices.contains(index + 1) ? lines[index + 1].time : nil
        let total = Double(max(line.text.count, 1))
        if !line.words.isEmpty {
            // By the words' own letters, so the line reaches 1 when its last word is sung.
            let letters = Double(max(line.words.reduce(0) { $0 + $1.text.count }, 1))
            var sung = 0.0
            for (number, word) in line.words.enumerated() {
                guard position >= word.time else { break }
                let end = number + 1 < line.words.count ? line.words[number + 1].time : (next ?? word.time + 1)
                let span = max(end - word.time, 0.05)
                sung += Double(word.text.count) * min((position - word.time) / span, 1)
            }
            return min(sung / letters, 1)
        }
        // Most of the gap to the next line, but no slower than the pace for a line before a
        // long instrumental break.
        let paced = max(total * Self.secondsPerCharacter, 2.5)
        let length = max(next.map { min(($0 - line.time) * 0.9, paced) } ?? paced, 0.3)
        return min((position - line.time) / length, 1)
    }

    /// Splits enhanced LRC text ("<00:01.00>Hello <00:01.50>world") into plain text and words.
    static func words(in text: Substring) -> (String, [LyricWord]) {
        guard text.contains("<") else { return (text.trimmingCharacters(in: .whitespaces), []) }
        var words: [LyricWord] = []
        var plain = ""
        var rest = text
        var pendingTime: TimeInterval?
        while !rest.isEmpty {
            if rest.hasPrefix("<"), let close = rest.firstIndex(of: ">"), let time = Self.time(rest[rest.index(after: rest.startIndex)..<close]) {
                pendingTime = time
                rest = rest[rest.index(after: close)...]
                continue
            }
            let nextTag = rest.dropFirst().firstIndex(of: "<") ?? rest.endIndex
            let piece = String(rest[..<nextTag])
            if let time = pendingTime, !piece.trimmingCharacters(in: .whitespaces).isEmpty {
                words.append(LyricWord(time: time, text: piece))
            } else if var last = words.popLast() {
                last.text += piece
                words.append(last)
            }
            plain += piece
            pendingTime = nil
            rest = rest[nextTag...]
        }
        let trimmed = plain.trimmingCharacters(in: .whitespaces)
        // Keep the word texts adding up to the line's text.
        if let first = words.first {
            words[0].text = String(first.text.drop { $0 == " " })
        }
        if let last = words.last {
            words[words.count - 1].text = String(last.text.reversed().drop { $0 == " " }.reversed())
        }
        return (trimmed, words)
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

    /// Every version with words, to pick from by hand: timed first, then the closest length, whatever
    /// the length; the same words once.
    public static func choices(_ records: [LRCLIBRecord], duration: TimeInterval?) -> [LRCLIBRecord] {
        let words = records.filter { $0.hasSynced || $0.hasPlain }
        let ranked = words.enumerated().sorted { lhs, rhs in
            let left = rank(lhs.element, duration), right = rank(rhs.element, duration)
            return left != right ? left < right : lhs.offset < rhs.offset
        }
        var seen: Set<String> = []
        return ranked.map(\.element).filter { seen.insert($0.hasSynced ? $0.syncedLyrics ?? "" : $0.plainLyrics ?? "").inserted }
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
