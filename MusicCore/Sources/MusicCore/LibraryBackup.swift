import Foundation

/// A copy of the phone library saved to Files, so a reinstall (a sideloaded app can be deleted
/// when its signing lapses) does not lose likes, playlists and history.
public struct LibraryBackup: Codable, Equatable, Sendable {
    public static let currentVersion = 1

    public var version: Int
    public var exportedAt: Date
    public var library: LocalLibrary

    public init(library: LocalLibrary, exportedAt: Date) {
        version = Self.currentVersion
        self.exportedAt = exportedAt
        self.library = library
    }

    /// Readable JSON with ISO 8601 dates.
    public func encoded() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(self)
    }

    /// Reads a backup file, or the app's own `library.json` copied out of the phone.
    public static func library(from data: Data) throws -> LocalLibrary {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        if let backup = try? decoder.decode(LibraryBackup.self, from: data) {
            guard backup.version <= currentVersion else { throw BackupError.newerVersion(backup.version) }
            return backup.library
        }
        // A bare library.json: missing fields decode as empty, so require one of its own keys.
        let keys = (try? JSONSerialization.jsonObject(with: data) as? [String: Any]).map { Set($0.keys) } ?? []
        guard !keys.isDisjoint(with: ["liked", "playlists", "history"]),
              let library = try? JSONDecoder().decode(LocalLibrary.self, from: data) else {
            throw BackupError.notABackup
        }
        return library
    }

    public enum BackupError: Error, Equatable, LocalizedError {
        case notABackup
        case newerVersion(Int)

        public var errorDescription: String? {
            switch self {
            case .notABackup: "That file is not a Music App library backup."
            case .newerVersion: "That backup was made by a newer version of the app."
            }
        }
    }
}

/// What a restore added, for the message after it.
public struct MergeSummary: Equatable, Sendable {
    public var liked = 0
    public var playlists = 0
    public var plays = 0

    public init(liked: Int = 0, playlists: Int = 0, plays: Int = 0) {
        self.liked = liked
        self.playlists = playlists
        self.plays = plays
    }

    public var isEmpty: Bool { liked == 0 && playlists == 0 && plays == 0 }
}

extension LocalLibrary {
    /// Adds a backup to this library without losing anything on the phone: liked songs missing
    /// here go after the phone's own, playlists are matched by id (the newer edit wins), plays are
    /// combined newest first within the usual 90 days and 5,000 plays, and searches are combined.
    public mutating func merge(_ other: LocalLibrary, now: Date) -> MergeSummary {
        var summary = MergeSummary()

        var known = Set(liked.compactMap(\.videoId))
        let missingLikes = other.liked.filter { item in item.videoId.map { known.insert($0).inserted } ?? false }
        liked += missingLikes
        summary.liked = missingLikes.count

        for playlist in other.playlists {
            if let index = playlists.firstIndex(where: { $0.id == playlist.id }) {
                if playlist.updated > playlists[index].updated { playlists[index] = playlist }
            } else {
                playlists.append(playlist)
                summary.playlists += 1
            }
        }

        let before = history.count
        var seen = Set(history.map { "\($0.item.videoId ?? $0.item.id)|\($0.at.timeIntervalSince1970)" })
        let extra = other.history.filter { seen.insert("\($0.item.videoId ?? $0.item.id)|\($0.at.timeIntervalSince1970)").inserted }
        let cutoff = now.addingTimeInterval(-Double(Self.historyDays) * 86_400)
        history = (history + extra).filter { $0.at >= cutoff }.sorted { $0.at > $1.at }
        if history.count > Self.historyLimit { history.removeLast(history.count - Self.historyLimit) }
        summary.plays = max(0, history.count - before)
        // Archived months: each month from whichever copy counted more plays.
        for month in other.months {
            if let index = months.firstIndex(where: { $0.month == month.month }) {
                if month.plays > months[index].plays { months[index] = month }
            } else {
                months.append(month)
            }
        }
        months.sort { $0.month > $1.month }
        for month in other.spotifyMonths {
            if let index = spotifyMonths.firstIndex(where: { $0.month == month.month }) {
                if month.plays > spotifyMonths[index].plays { spotifyMonths[index] = month }
            } else {
                spotifyMonths.append(month)
            }
        }
        spotifyMonths.sort { $0.month > $1.month }

        for query in other.recentSearches
        where !recentSearches.contains(where: { $0.caseInsensitiveCompare(query) == .orderedSame }) {
            recentSearches.append(query)
        }
        if recentSearches.count > Self.searchLimit { recentSearches.removeLast(recentSearches.count - Self.searchLimit) }
        let foundIds = Set(recentFound.map(\.id))
        recentFound = Array((recentFound + other.recentFound.filter { !foundIds.contains($0.id) }).prefix(Self.foundLimit))

        var hiddenIds = Set(hidden.compactMap(\.videoId))
        hidden += other.hidden.filter { item in item.videoId.map { hiddenIds.insert($0).inserted } ?? false }
        for artist in other.hiddenArtists where !isArtistHidden(name: artist.title, id: artist.browseId) {
            hiddenArtists.append(artist)
        }
        var followedIds = Set(followed.compactMap(\.browseId))
        followed += other.followed.filter { item in item.browseId.map { followedIds.insert($0).inserted } ?? false }
        for item in other.saved where !isSaved(item) { saved.append(item) }
        for entry in other.snoozed where !snoozed.contains(where: { $0.item.videoId == entry.item.videoId }) {
            snoozed.append(entry)
        }
        for smart in other.smartPlaylists where !smartPlaylists.contains(where: { $0.id == smart.id }) {
            smartPlaylists.append(smart)
        }
        mergeBookmarks(other.bookmarks)
        var unsuggestedIds = Set(unsuggested.compactMap(\.videoId))
        unsuggested += other.unsuggested.filter { item in item.videoId.map { unsuggestedIds.insert($0).inserted } ?? false }
        if unsuggested.count > Self.unsuggestedLimit { unsuggested.removeLast(unsuggested.count - Self.unsuggestedLimit) }
        for artist in other.unsuggestedArtists where !isArtistUnsuggested(name: artist.title, id: artist.browseId) {
            unsuggestedArtists.append(artist)
        }
        for item in other.privateSongs where !isPrivateSong(item.videoId) && privateSongs.count < Self.privateSongLimit {
            privateSongs.append(item)
        }
        for item in other.dialSongs where !isInDial(item.videoId) { toggleDial(item) }
        for item in other.later where !isLater(item) { later.append(item) }
        if later.count > Self.laterLimit { later.removeFirst(later.count - Self.laterLimit) }
        for item in other.pins where !isPinned(item) && pins.count < Self.pinLimit { pins.append(item) }
        return summary
    }
}
