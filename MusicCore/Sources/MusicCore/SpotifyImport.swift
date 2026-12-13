import Foundation

/// A song named in a Spotify data export.
public struct SpotifyTrack: Hashable, Sendable {
    public var title: String
    public var artist: String
    public var album: String
    /// The YouTube Music song a CSV names (this app's Export as CSV): that search result wins.
    public var videoId: String?

    public init(title: String, artist: String, album: String = "", videoId: String? = nil) {
        self.title = title
        self.artist = artist
        self.album = album
        self.videoId = videoId
    }

    /// What to search YouTube Music for.
    public var query: String { "\(title) \(artist)" }
}

/// A playlist from a Spotify data export.
public struct SpotifyPlaylist: Hashable, Sendable, Identifiable {
    public var name: String
    public var tracks: [SpotifyTrack]

    public init(name: String, tracks: [SpotifyTrack]) {
        self.name = name
        self.tracks = tracks
    }

    public var id: String { name }
}

/// What a Spotify "Account data" export holds that the app can use: liked songs
/// (`YourLibrary.json`), playlists (`Playlist1.json`, `Playlist2.json`…) and listening history
/// (`SpotifyHistory`). The files are read on the phone; only song titles and artists are searched
/// on YouTube Music.
public struct SpotifyExport: Hashable, Sendable {
    public var liked: [SpotifyTrack] = []
    public var playlists: [SpotifyPlaylist] = []
    public var listens: [SpotifyListen] = []

    public init(liked: [SpotifyTrack] = [], playlists: [SpotifyPlaylist] = []) {
        self.liked = liked
        self.playlists = playlists
    }

    public var isEmpty: Bool { liked.isEmpty && playlists.allSatisfy(\.tracks.isEmpty) && listens.isEmpty }
    public var trackCount: Int { liked.count + playlists.reduce(0) { $0 + $1.tracks.count } }

    /// Reads one export file; files it does not recognise add nothing.
    public mutating func add(json data: Data) throws {
        let root = try JSONSerialization.jsonObject(with: data)
        // History files are a list of plays.
        if let entries = root as? [[String: Any]] {
            listens += entries.compactMap(SpotifyHistory.listen)
            return
        }
        guard let object = root as? [String: Any] else { return }
        if let tracks = object["tracks"] as? [[String: Any]] {
            liked += tracks.compactMap { entry in
                Self.track(title: entry["track"], artist: entry["artist"], album: entry["album"])
            }
        }
        if let lists = object["playlists"] as? [[String: Any]] {
            for list in lists {
                let name = (list["name"] as? String)?.trimmingCharacters(in: .whitespaces) ?? ""
                let items = (list["items"] as? [[String: Any]] ?? []).compactMap { item -> SpotifyTrack? in
                    guard let track = item["track"] as? [String: Any] else { return nil }
                    return Self.track(title: track["trackName"], artist: track["artistName"], album: track["albumName"])
                }
                guard !items.isEmpty else { continue }
                if let index = playlists.firstIndex(where: { $0.name == name }) {
                    playlists[index].tracks += items
                } else {
                    playlists.append(SpotifyPlaylist(name: name.isEmpty ? "Spotify playlist" : name, tracks: items))
                }
            }
        }
    }

    /// A CSV playlist (`PlaylistCSV.tracks`) named after its file; returns the songs found.
    @discardableResult
    public mutating func add(csv text: String, name: String) -> Int {
        add(PlaylistCSV.tracks(text), name: name)
    }

    /// An M3U or M3U8 playlist (`PlaylistM3U.tracks`) named after its file; returns the songs found.
    @discardableResult
    public mutating func add(m3u text: String, name: String) -> Int {
        add(PlaylistM3U.tracks(text), name: name)
    }

    private mutating func add(_ tracks: [SpotifyTrack], name: String) -> Int {
        guard !tracks.isEmpty else { return 0 }
        let name = name.trimmingCharacters(in: .whitespaces)
        playlists.append(SpotifyPlaylist(name: name.isEmpty ? "Imported playlist" : name, tracks: tracks))
        return tracks.count
    }

    static func track(title: Any?, artist: Any?, album: Any?) -> SpotifyTrack? {
        guard let title = (title as? String)?.trimmingCharacters(in: .whitespaces), !title.isEmpty else { return nil }
        let artist = (artist as? String)?.trimmingCharacters(in: .whitespaces) ?? ""
        return SpotifyTrack(title: title, artist: artist, album: (album as? String) ?? "")
    }

    /// The YouTube Music song that is this track: same title (ignoring "(feat. …)", "- Remastered"
    /// and case) and an overlapping artist; else the first result whose title matches; else nil.
    public static func match(_ track: SpotifyTrack, in results: [MediaItem]) -> MediaItem? {
        let title = normalized(track.title)
        let artist = normalized(track.artist)
        let candidates = results.filter { $0.isTrack && $0.videoId != nil }
        if let videoId = track.videoId, let exact = candidates.first(where: { $0.videoId == videoId }) {
            return exact
        }
        let titled = candidates.filter { candidate in
            let other = normalized(candidate.title)
            return other == title || other.hasPrefix(title + " ") || title.hasPrefix(other + " ")
        }
        if let both = titled.first(where: { sharesArtist(normalized($0.artist.isEmpty ? $0.subtitle : $0.artist), artist) }) {
            return both
        }
        return titled.first
    }

    static func sharesArtist(_ lhs: String, _ rhs: String) -> Bool {
        guard !lhs.isEmpty, !rhs.isEmpty else { return false }
        if lhs.contains(rhs) || rhs.contains(lhs) { return true }
        let left = Set(lhs.split(separator: " ")), right = Set(rhs.split(separator: " "))
        return !left.isDisjoint(with: right)
    }

    /// Lower case, no brackets, no "feat." credits or remaster notes, letters and digits only.
    static func normalized(_ text: String) -> String {
        var value = text.lowercased()
        value = value.replacingOccurrences(of: #"\s*[\(\[][^\)\]]*[\)\]]"#, with: "", options: .regularExpression)
        value = value.replacingOccurrences(of: #"\s+-\s+.*$"#, with: "", options: .regularExpression)
        value = value.replacingOccurrences(of: #"\s(feat\.?|ft\.?|featuring)\s.*$"#, with: "", options: .regularExpression)
        let kept = value.unicodeScalars.map { CharacterSet.alphanumerics.contains($0) ? Character($0) : " " }
        return String(kept).split(separator: " ").joined(separator: " ")
    }
}
