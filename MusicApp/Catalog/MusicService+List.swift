import MusicCore

/// What a list page's Play button starts, so the button knows when that is what plays.
struct PlaySource {
    /// The name the list plays under; nil: any (an artist's songs, shuffle or mix).
    var name: String?
    var list: MediaItem?
}

/// The list the music comes from: the player's link to it, and Pause on that list's own page.
extension MusicService {
    /// The list or artist playing, when it has a page.
    var playingList: MediaItem? {
        guard let name = playingFrom else { return nil }
        if let source = playingSource, source.name == name { return source.list }
        // A phone list back after a relaunch knows only its ID.
        guard name == upNext.contextName, let id = upNext.sourceID else { return nil }
        return MediaItem(kind: .playlist, title: name, browseId: id)
    }

    /// Whether this list is the one playing or paused; one that has ended starts over.
    func isCurrent(_ source: PlaySource) -> Bool {
        guard resumeSong == nil, let from = playingFrom, source.name == nil || source.name == from else { return false }
        if !isPlaying, upNext.isPhoneList, upNext.context.isEmpty { return false }
        guard let list = source.list, let playing = playingList else { return source.name != nil }
        if let id = list.browseId, let other = playing.browseId { return id == other }
        return list.playlistId != nil && list.playlistId == playing.playlistId
    }

    /// Notes the page of what just started, when `play` was not given it.
    func noteSource(_ list: MediaItem) {
        if let name = playingFrom { playingSource = (name, list) }
    }
}
