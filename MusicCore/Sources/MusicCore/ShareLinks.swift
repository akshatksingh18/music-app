import Foundation

extension MediaItem {
    /// The YouTube Music address of the song, list or artist, for sharing (and its QR code).
    public var shareLink: URL? {
        if isTrack, let videoId { return URL(string: "https://music.youtube.com/watch?v=\(videoId)") }
        if let playlistId, !playlistId.hasPrefix("RD") { return URL(string: "https://music.youtube.com/playlist?list=\(playlistId)") }
        if let browseId { return URL(string: "https://music.youtube.com/browse/\(browseId)") }
        return nil
    }

    /// A song's address that starts at a moment (whole seconds; the start gives the plain link).
    public func shareLink(at seconds: Double) -> URL? {
        guard isTrack, let link = shareLink else { return shareLink }
        let second = Int(max(0, seconds))
        guard second > 0 else { return link }
        return URL(string: link.absoluteString + "&t=\(second)")
    }
}
