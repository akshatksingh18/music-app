import Foundation

/// A playlist kept on the phone.
public struct LocalPlaylist: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var name: String
    public var items: [MediaItem]
    public var updated: Date
    /// Kept at the top of Library.
    public var pinned = false
    /// Akshat's own cover photo (a small JPEG), in place of the four artworks.
    public var cover: Data?
    /// The Library folder it sits in (nil: not in a folder).
    public var folder: String?
    /// Akshat's description, shown under the name (Spotify's and Apple Music's playlist notes).
    public var about: String?
    /// New songs go in at the top rather than the end (Metrolist's insertion order).
    public var addsToTop = false
    /// Its songs, played from it, stay out of history, stats, mixes and scrobbles (Spotify's
    /// "Exclude from your taste profile"; for sleep or focus lists).
    public var playsPrivate = false
    /// Every song liked in the app goes in too (Spotify's Save locations); unliking leaves it.
    public var collectsLikes = false
    /// A short note per song, by video (Spotify's Playlist Notes), shown under it and shared.
    public var notes: [String: String] = [:]

    public init(id: UUID = UUID(), name: String, items: [MediaItem] = [], updated: Date, pinned: Bool = false) {
        self.id = id
        self.name = name
        self.items = items
        self.updated = updated
        self.pinned = pinned
    }

    /// Reads files saved before a field existed (a missing field takes its default).
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        name = try container.decode(String.self, forKey: .name)
        items = try container.decodeIfPresent([MediaItem].self, forKey: .items) ?? []
        updated = try container.decodeIfPresent(Date.self, forKey: .updated) ?? Date(timeIntervalSince1970: 0)
        pinned = try container.decodeIfPresent(Bool.self, forKey: .pinned) ?? false
        cover = try container.decodeIfPresent(Data.self, forKey: .cover)
        folder = try container.decodeIfPresent(String.self, forKey: .folder)
        about = try container.decodeIfPresent(String.self, forKey: .about)
        addsToTop = try container.decodeIfPresent(Bool.self, forKey: .addsToTop) ?? false
        playsPrivate = try container.decodeIfPresent(Bool.self, forKey: .playsPrivate) ?? false
        collectsLikes = try container.decodeIfPresent(Bool.self, forKey: .collectsLikes) ?? false
        notes = try container.decodeIfPresent([String: String].self, forKey: .notes) ?? [:]
    }
}
