import Foundation

/// YouTube Music's album page can list a song by its music video, which sounds different (spoken
/// intros, other lengths). The album's own playlist page has the recordings, in the same order.
extension CollectionPage {
    /// Whether any track is a music video, so the playlist page is worth asking for.
    public var hasVideoTracks: Bool { tracks.contains { $0.kind == .video && $0.videoId != nil } }

    /// Each music video becomes the album's recording of the same name: the one at its place in
    /// `recordings`, else the first of that name not used yet. `keeping` holds the videos already
    /// downloaded or liked, which stay as they are.
    public mutating func takeRecordings(from recordings: [MediaItem], keeping: Set<String> = []) {
        func name(_ item: MediaItem) -> String {
            item.title.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil).trimmingCharacters(in: .whitespaces)
        }
        var used = Set(tracks.compactMap(\.videoId))
        for index in tracks.indices where tracks[index].kind == .video {
            guard let old = tracks[index].videoId, !keeping.contains(old) else { continue }
            let title = name(tracks[index])
            func fits(_ item: MediaItem) -> Bool {
                guard item.kind == .song, let id = item.videoId else { return false }
                return !used.contains(id) && name(item) == title
            }
            let same = recordings.indices.contains(index) && fits(recordings[index]) ? recordings[index] : nil
            guard let recording = same ?? recordings.first(where: fits), let id = recording.videoId else { continue }
            used.insert(id)
            tracks[index].videoId = id
            tracks[index].kind = .song
            tracks[index].duration = recording.duration ?? tracks[index].duration
            playsOwnTracks = true
        }
    }
}
