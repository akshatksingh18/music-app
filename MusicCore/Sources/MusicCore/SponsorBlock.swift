import Foundation

/// A part of a music video to skip: an intro, talking or a scene with no music.
public struct SkipSegment: Codable, Equatable, Sendable {
    public var start: Double
    public var end: Double

    public init(start: Double, end: Double) {
        self.start = start
        self.end = end
    }
}

/// SponsorBlock's community-marked non-music parts of music videos (`music_offtopic`). Asked
/// for by the first four characters of the video ID's SHA-256, so the server never learns the
/// song; the answer lists every video sharing that prefix and the app keeps its own.
public enum SponsorBlock {
    public static let category = "music_offtopic"
    public static let prefixLength = 4
    /// A part covering nearly the whole video marks a video that is not music, not a part to skip.
    static let wholeVideoShare = 0.9
    static let minimumLength = 1.0

    /// The request for a hash prefix (lowercase hex).
    public static func url(hashPrefix: String) -> URL? {
        var components = URLComponents()
        components.scheme = "https"
        components.host = "sponsor.ajay.app"
        components.path = "/api/skipSegments/" + hashPrefix.prefix(prefixLength).lowercased()
        components.queryItems = [
            URLQueryItem(name: "categories", value: "[\"\(category)\"]"),
            URLQueryItem(name: "actionType", value: "skip"),
        ]
        return components.url
    }

    /// The video's parts to skip, in order, overlapping ones joined.
    public static func segments(in data: Data, videoId: String) -> [SkipSegment] {
        guard let entries = (try? JSONSerialization.jsonObject(with: data)) as? [[String: Any]],
              let entry = entries.first(where: { $0["videoID"] as? String == videoId }),
              let raw = entry["segments"] as? [[String: Any]] else { return [] }
        var found: [SkipSegment] = []
        for segment in raw {
            guard segment["category"] as? String ?? category == category,
                  segment["actionType"] as? String ?? "skip" == "skip",
                  let bounds = segment["segment"] as? [Any], bounds.count == 2 else { continue }
            let start = number(bounds[0]), end = number(bounds[1])
            guard start >= 0, end - start >= minimumLength else { continue }
            let duration = number(segment["videoDuration"])
            if duration > 0, end - start >= duration * wholeVideoShare { continue }
            found.append(SkipSegment(start: start, end: end))
        }
        return joined(found)
    }

    static func joined(_ segments: [SkipSegment]) -> [SkipSegment] {
        var result: [SkipSegment] = []
        for segment in segments.sorted(by: { $0.start < $1.start }) {
            if let last = result.last, segment.start <= last.end + 0.5 {
                result[result.count - 1].end = max(last.end, segment.end)
            } else {
                result.append(segment)
            }
        }
        return result
    }

    private static func number(_ value: Any?) -> Double {
        if let number = value as? NSNumber { return number.doubleValue }
        if let double = value as? Double { return double }
        if let int = value as? Int { return Double(int) }
        return 0
    }
}
