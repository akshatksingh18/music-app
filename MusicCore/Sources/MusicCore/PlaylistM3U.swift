import Foundation

/// M3U and M3U8 playlists for import (ArchiveTune's M3U import): other players' exports, read
/// for each song's title and artist; a YouTube or YouTube Music link picks that exact song.
public enum PlaylistM3U {
    /// One track per entry, named by its `#EXTINF` line ("Artist - Title"), else a link's video
    /// id or the file name (a leading track number dropped); comments and blank lines are skipped.
    public static func tracks(_ text: String) -> [SpotifyTrack] {
        var tracks: [SpotifyTrack] = []
        var info: String?
        for raw in text.split(whereSeparator: \.isNewline) {
            let line = raw.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "\u{FEFF}", with: "")
            if line.isEmpty { continue }
            if line.hasPrefix("#") {
                if line.uppercased().hasPrefix("#EXTINF:"), let comma = line.firstIndex(of: ",") {
                    info = String(line[line.index(after: comma)...]).trimmingCharacters(in: .whitespaces)
                }
                continue
            }
            let id = videoId(in: line)
            let name = info.flatMap { $0.isEmpty ? nil : $0 } ?? id ?? fileName(line)
            info = nil
            var track = split(name)
            track?.videoId = id
            if let track { tracks.append(track) }
        }
        return tracks
    }

    /// "Artist - Title" as a track; a name without " - " is the title alone, and a number before
    /// it ("03 - Title") is a track number, not an artist.
    static func split(_ name: String) -> SpotifyTrack? {
        guard let dash = name.range(of: " - ") else { return SpotifyExport.track(title: name, artist: nil, album: nil) }
        let first = name[..<dash.lowerBound].trimmingCharacters(in: .whitespaces)
        let rest = name[dash.upperBound...].trimmingCharacters(in: .whitespaces)
        if first.allSatisfy(\.isNumber) { return split(rest) }
        return SpotifyExport.track(title: rest, artist: first, album: nil)
    }

    /// The file's name without folders, extension or a leading track number ("07. ", "07 - ").
    static func fileName(_ entry: String) -> String {
        let decoded = entry.removingPercentEncoding ?? entry
        var name = decoded.split(whereSeparator: { $0 == "/" || $0 == "\\" }).last.map(String.init) ?? decoded
        if let dot = name.lastIndex(of: "."), name.distance(from: dot, to: name.endIndex) <= 5 {
            name = String(name[..<dot])
        }
        let digits = name.prefix { $0.isNumber }
        if !digits.isEmpty, digits.count <= 3, name.dropFirst(digits.count).first.map({ $0 == "." || $0 == " " || $0 == "_" }) == true {
            name = String(name.dropFirst(digits.count)).trimmingCharacters(in: CharacterSet(charactersIn: ". _-"))
        }
        return name
    }

    /// The video id in a youtube.com, music.youtube.com or youtu.be link; nil for anything else.
    static func videoId(in entry: String) -> String? {
        guard let url = URL(string: entry), let host = url.host?.lowercased() else { return nil }
        let id: String?
        if host == "youtu.be" {
            id = url.pathComponents.dropFirst().first
        } else if host == "youtube.com" || host.hasSuffix(".youtube.com") {
            id = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "v" }?.value
        } else {
            id = nil
        }
        guard let id, id.count == 11, id.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" }) else { return nil }
        return id
    }
}
