import Foundation

/// A YouTube or YouTube Music address pasted into Search.
public enum MusicLink: Hashable, Sendable {
    case song(videoId: String)
    case list(MediaItem)

    /// The song, list or artist an address names; nil for any other text or site.
    public init?(_ text: String) {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.contains(where: \.isWhitespace) else { return nil }
        let address = text.lowercased().hasPrefix("http") ? text : "https://" + text
        if let id = PlaylistM3U.videoId(in: address) {
            self = .song(videoId: id)
            return
        }
        guard let parts = URLComponents(string: address), let host = parts.host?.lowercased(),
              host == "youtube.com" || host.hasSuffix(".youtube.com") else { return nil }
        func valid(_ id: String) -> Bool { id.count > 2 && id.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-" || $0 == "_") } }
        let path = parts.path.split(separator: "/").map(String.init)
        if path.first == "playlist", let id = parts.queryItems?.first(where: { $0.name == "list" })?.value, valid(id) {
            self = .list(MediaItem(kind: .playlist, title: "Playlist", playlistId: id, browseId: "VL" + id))
        } else if path.count == 2, ["browse", "channel"].contains(path[0]), valid(path[1]) {
            let id = path[1]
            if id.hasPrefix("MPREb_") {
                self = .list(MediaItem(kind: .album, title: "Album", browseId: id))
            } else if id.hasPrefix("UC") {
                self = .list(MediaItem(kind: .artist, title: "Artist", browseId: id))
            } else if id.hasPrefix("VL") {
                self = .list(MediaItem(kind: .playlist, title: "Playlist", browseId: id))
            } else {
                return nil
            }
        } else {
            return nil
        }
    }
}
