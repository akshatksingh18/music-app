import Foundation

/// Where long tracks (DJ mixes, full albums as one video, talks: 20 minutes or more) were left,
/// so playing one again carries on from there. A track played to its last minute starts over.
public struct LongPlaces: Codable, Equatable, Sendable {
    public struct Place: Codable, Equatable, Sendable {
        public var videoId: String
        public var position: Double
        public var at: Date
    }

    /// Tracks this long (seconds) are remembered.
    public static let minimumLength: Double = 20 * 60
    /// Places nearer the start or the end than this (seconds) are not kept.
    public static let margin: Double = 60
    /// The most places kept, newest first.
    public static let limit = 30

    public private(set) var places: [Place] = []

    public init() {}

    private enum CodingKeys: String, CodingKey { case places }

    /// Read entry by entry: a damaged place drops alone.
    public init(from decoder: Decoder) throws {
        places = try decoder.container(keyedBy: CodingKeys.self).lossyArray(of: Place.self, forKey: .places)
    }

    /// Notes a long track's position while it plays; returns whether anything changed. A position
    /// in the first minute changes nothing (the jump back may not have happened yet); one in the
    /// last minute forgets the track.
    @discardableResult
    public mutating func note(videoId: String, position: Double, duration: Double, at date: Date) -> Bool {
        guard duration >= Self.minimumLength, position >= Self.margin else { return false }
        let index = places.firstIndex { $0.videoId == videoId }
        if position > duration - Self.margin {
            guard let index else { return false }
            places.remove(at: index)
            return true
        }
        if let index { places.remove(at: index) }
        places.insert(Place(videoId: videoId, position: position, at: date), at: 0)
        if places.count > Self.limit { places.removeLast(places.count - Self.limit) }
        return true
    }

    /// The places saved before, read late (before the first unlock settings read empty), with
    /// the ones noted since on top.
    public func recovered(_ saved: LongPlaces) -> LongPlaces {
        var merged = saved
        for place in places.reversed() {
            merged.places.removeAll { $0.videoId == place.videoId }
            merged.places.insert(place, at: 0)
        }
        if merged.places.count > Self.limit { merged.places.removeLast(merged.places.count - Self.limit) }
        return merged
    }

    /// Where to carry on in a track, if it was left part way.
    public func place(of videoId: String?) -> Double? {
        guard let videoId else { return nil }
        return places.first { $0.videoId == videoId }?.position
    }
}
