import Foundation

/// Never play this song and Don't play this artist: hidden songs and artists are skipped when
/// they start, left out of lists from the phone, history and suggestions. Don't suggest (a song
/// or an artist) only keeps it out of suggestions.
extension LocalLibrary {
    public func isHidden(_ videoId: String?) -> Bool {
        guard let videoId else { return false }
        return hidden.contains { $0.videoId == videoId }
    }

    /// Hides or unhides a song; returns whether it is now hidden.
    @discardableResult
    public mutating func toggleHidden(_ item: MediaItem) -> Bool {
        guard let videoId = item.videoId else { return false }
        if let index = hidden.firstIndex(where: { $0.videoId == videoId }) {
            hidden.remove(at: index)
            return false
        }
        hidden.insert(item, at: 0)
        return true
    }

    public static let unsuggestedLimit = 500

    public func isUnsuggested(_ videoId: String?) -> Bool {
        guard let videoId else { return false }
        return unsuggested.contains { $0.videoId == videoId }
    }

    /// Don't suggest: marks or unmarks a song (the oldest of over 500 go); returns whether it is
    /// now marked. Suggestions (Discover, Suggested songs, Smart shuffle) leave marked songs out.
    @discardableResult
    public mutating func toggleUnsuggested(_ item: MediaItem) -> Bool {
        guard let videoId = item.videoId else { return false }
        if let index = unsuggested.firstIndex(where: { $0.videoId == videoId }) {
            unsuggested.remove(at: index)
            return false
        }
        unsuggested.insert(item, at: 0)
        if unsuggested.count > Self.unsuggestedLimit { unsuggested.removeLast(unsuggested.count - Self.unsuggestedLimit) }
        return true
    }

    /// Songs suggestions must leave out: hidden or marked Don't suggest.
    public var unsuggestableIds: Set<String> {
        Set(hidden.compactMap(\.videoId)).union(unsuggested.compactMap(\.videoId))
    }

    /// Never to play: the song is hidden or snoozed, or one of its artists is hidden.
    public func isBlocked(_ item: MediaItem) -> Bool {
        isHidden(item.videoId) || isSnoozed(item.videoId) || hiddenArtist(of: item) != nil
    }

    /// The hidden artist a song is by, if any: the same artist page, or the same name as one of
    /// the song's credited artists ("A & B", "A, B", "A feat. B").
    public func hiddenArtist(of item: MediaItem) -> MediaItem? { Self.artist(of: item, in: hiddenArtists) }

    public func isArtistHidden(name: String, id: String?) -> Bool {
        hiddenArtists.contains { Self.sameArtist($0, name: name, id: id) }
    }

    /// Hides or unhides an artist by name (and page, when known); returns whether it is now hidden.
    @discardableResult
    public mutating func toggleHiddenArtist(name: String, id: String?, thumbnail: URL? = nil) -> Bool {
        Self.toggle(&hiddenArtists, name: name, id: id, thumbnail: thumbnail)
    }

    public func isArtistUnsuggested(name: String, id: String?) -> Bool {
        unsuggestedArtists.contains { Self.sameArtist($0, name: name, id: id) }
    }

    /// Don't suggest this artist (Deezer's Manage My Recommendations): marks or unmarks an artist;
    /// returns whether it is now marked. Its songs still play when chosen and in your lists.
    @discardableResult
    public mutating func toggleUnsuggestedArtist(name: String, id: String?, thumbnail: URL? = nil) -> Bool {
        Self.toggle(&unsuggestedArtists, name: name, id: id, thumbnail: thumbnail)
    }

    /// Suggested songs that may be offered: none by an artist marked Don't suggest.
    public func suggestable(_ items: [MediaItem]) -> [MediaItem] {
        guard !unsuggestedArtists.isEmpty else { return items }
        return items.filter { Self.artist(of: $0, in: unsuggestedArtists) == nil }
    }

    /// The artist of `artists` a song is by: the same artist page, or one of its credited names.
    static func artist(of item: MediaItem, in artists: [MediaItem]) -> MediaItem? {
        guard !artists.isEmpty else { return nil }
        if let id = item.artistId, let match = artists.first(where: { $0.browseId == id }) { return match }
        let names = Set(artistNames(item.artist.isEmpty ? item.subtitle : item.artist))
        guard !names.isEmpty else { return nil }
        return artists.first { names.contains(normalized($0.title)) }
    }

    /// Adds an artist (by name, and page when known) to `artists` or takes it out; whether it is in.
    private static func toggle(_ artists: inout [MediaItem], name: String, id: String?, thumbnail: URL?) -> Bool {
        let name = name.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else { return false }
        if let index = artists.firstIndex(where: { sameArtist($0, name: name, id: id) }) {
            artists.remove(at: index)
            return false
        }
        artists.insert(MediaItem(kind: .artist, title: name, thumbnail: thumbnail, browseId: id), at: 0)
        return true
    }

    private static func sameArtist(_ artist: MediaItem, name: String, id: String?) -> Bool {
        if let id, let own = artist.browseId { return id == own }
        return normalized(artist.title) == normalized(name)
    }

    /// The credited artists of a song's artist line, normalized, with the whole line too (so
    /// "Simon & Garfunkel" matches as one name and as each).
    static func artistNames(_ line: String) -> [String] {
        let (whole, parts) = credited(line)
        return ([whole] + parts).map(normalized).filter { !$0.isEmpty }
    }

    /// Whether a song is by an artist (a normalized name, or the artist page `id`): among its
    /// credited artists, so features count too.
    static func isBy(_ item: MediaItem, artist wanted: String, id: String?) -> Bool {
        if let id, item.artistId == id { return true }
        return !wanted.isEmpty && artistNames(item.artist.isEmpty ? item.subtitle : item.artist).contains(wanted)
    }

    /// The first credited artist of a song (or an artist's own name), as shown: what Don't play
    /// this artist hides.
    public static func mainArtist(of item: MediaItem) -> String {
        if item.kind == .artist { return item.title }
        return credited(item.artist.isEmpty ? item.subtitle : item.artist).parts.first ?? ""
    }

    /// An artist line's artist part (a subtitle's text before " • ") and its credited names.
    private static func credited(_ line: String) -> (whole: String, parts: [String]) {
        let whole = (line.components(separatedBy: " • ").first ?? line).trimmingCharacters(in: .whitespaces)
        var text = whole
        for separator in [" & ", ", ", " feat. ", " ft. ", " featuring "] {
            text = text.replacingOccurrences(of: separator, with: "|", options: .caseInsensitive)
        }
        let parts = text.split(separator: "|").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        return (whole, parts)
    }

    static func normalized(_ name: String) -> String {
        name.trimmingCharacters(in: .whitespaces).folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
    }

    /// The songs of a list that are not hidden (by song or artist).
    public func playable(_ items: [MediaItem]) -> [MediaItem] {
        guard !hidden.isEmpty || !hiddenArtists.isEmpty || !snoozed.isEmpty else { return items }
        return items.filter { !isBlocked($0) }
    }
}
