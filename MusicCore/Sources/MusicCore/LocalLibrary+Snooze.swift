import Foundation

/// A song snoozed: skipped like a hidden one until `until`, then it plays again by itself
/// (Spotify's Snooze, Apple Music's "Suggest less" for a while).
public struct Snooze: Codable, Equatable, Sendable, Identifiable {
    public var item: MediaItem
    public var until: Date

    public var id: String { item.id }

    public init(item: MediaItem, until: Date) {
        self.item = item
        self.until = until
    }
}

extension LocalLibrary {
    public static let snoozeDays = 30

    /// Snoozed and not yet back.
    public func isSnoozed(_ videoId: String?, now: Date = Date()) -> Bool {
        snoozedUntil(videoId, now: now) != nil
    }

    /// When a snoozed song plays again; nil when it is not snoozed (or its time has passed).
    public func snoozedUntil(_ videoId: String?, now: Date = Date()) -> Date? {
        guard let videoId else { return nil }
        return snoozed.first { $0.item.videoId == videoId && $0.until > now }?.until
    }

    /// Snoozes a song for `days` from now (again from now if it already was); its end date.
    @discardableResult
    public mutating func snooze(_ item: MediaItem, now: Date, days: Int = snoozeDays) -> Date? {
        guard let videoId = item.videoId,
              let until = Calendar.current.date(byAdding: .day, value: days, to: now) else { return nil }
        snoozed.removeAll { $0.item.videoId == videoId }
        snoozed.insert(Snooze(item: item, until: until), at: 0)
        return until
    }

    public mutating func unsnooze(_ videoId: String?) {
        snoozed.removeAll { $0.item.videoId == videoId }
    }

    /// Forgets snoozes whose time has passed.
    public mutating func dropEndedSnoozes(now: Date) {
        snoozed.removeAll { $0.until <= now }
    }
}
