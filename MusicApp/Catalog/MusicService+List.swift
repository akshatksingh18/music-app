import Foundation
import MusicCore

/// The list playing, kept between launches: its page is marked and named before Resume too.
struct PlayingFrom: Codable {
    var name: String?
    var list: MediaItem?

    private static let key = "playingFrom"

    static func load() -> PlayingFrom? {
        UserDefaults.standard.data(forKey: key).flatMap { try? JSONDecoder().decode(PlayingFrom.self, from: $0) }
    }

    func save() {
        if let data = try? JSONEncoder().encode(self) { UserDefaults.standard.set(data, forKey: Self.key) }
    }
}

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
        guard let name = fromName else { return nil }
        if let source = playingSource, source.name == name { return source.list }
        if playingFrom == nil, leftFrom?.name == name, let list = leftFrom?.list { return list }
        // A phone list back after a relaunch knows only its ID.
        guard name == upNext.contextName, let id = upNext.sourceID else { return nil }
        return MediaItem(kind: .playlist, title: name, browseId: id)
    }

    /// Whether this list is the one playing or paused; one that has ended starts over.
    func isCurrent(_ source: PlaySource) -> Bool {
        guard resumeSong == nil else { return false }
        if !isPlaying, upNext.isPhoneList, upNext.context.isEmpty { return false }
        return isFrom(source)
    }

    /// Whether the song shown in the players comes from this list, also before Resume.
    func isFrom(_ source: PlaySource) -> Bool {
        guard let from = fromName, source.name == nil || source.name == from else { return false }
        guard let list = source.list, let playing = playingList else { return source.name != nil }
        if let id = list.browseId, let other = playing.browseId { return id == other }
        return list.playlistId != nil && list.playlistId == playing.playlistId
    }

    /// Whether this is the song in the players, or the list or artist it comes from.
    func isNow(_ item: MediaItem) -> Bool {
        guard item.isTrack || item.kind == .unknown else { return isFrom(PlaySource(list: item)) }
        return item.videoId != nil && item.videoId == (resumeSong?.videoId ?? player.state.videoId)
    }

    /// Notes the page of what just started, when `play` was not given it.
    func noteSource(_ list: MediaItem) {
        guard let name = playingFrom else { return }
        playingSource = (name, list)
        PlayingFrom(name: name, list: list).save()
    }

    /// The name the music plays from; before Resume, the one it was left at.
    var fromName: String? {
        guard resumeSong != nil else { return playingFrom }
        return playingFrom ?? leftFrom?.name ?? upNext.contextName
    }

    /// Resume, or Next before it: the list left carries its name and page on.
    func carryOnFrom(_ name: String?) {
        let list = playingList
        playingFrom = name
        if let list { noteSource(list) }
    }
}
