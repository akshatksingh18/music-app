import AVFoundation
import Foundation
import MusicCore

/// What Siri, Shortcuts and the Home Screen quick actions start.
extension MusicService {
    /// Carries on: the song paused in the page, or the last song played. Returns its title.
    @discardableResult
    func resume() -> String? {
        let state = player.state
        if !state.title.isEmpty {
            if !state.isPlaying { player.control(.play) }
            return state.title
        }
        // Between two songs: the next one is already on its way.
        if let startingSong { return startingSong.title }
        if let point = resumePoint, let videoId = point.item.videoId {
            playAnyway = videoId
            let nearEnd = point.item.duration.map { point.position > $0 - 8 } ?? false
            // The phone list and queue playing when the app closed come back with their song;
            // otherwise the song plays with its radio.
            starting = point.item
            if upNext.playing?.videoId == videoId, upNext.isPhoneList || !upNext.queued.isEmpty {
                // A phone list steps on by itself; queued songs alone come before the page's list.
                let pageList = upNext.isPhoneList ? nil : point.playlistId ?? point.item.radioPlaylistId
                resumeTrack(videoId, playlist: pageList, at: nearEnd ? 0 : point.position)
                playingFrom = upNext.contextName ?? "Where you left off"
                player.record("Resumed with \(upNext.contextName ?? "the queue") (\(upNext.queued.count + upNext.context.count) songs after)")
            } else {
                upNext.endContext()
                resumeTrack(videoId, playlist: point.playlistId ?? point.item.radioPlaylistId, at: nearEnd ? 0 : point.position)
                playingFrom = "Where you left off"
            }
            syncUpNext()
            return point.item.title
        }
        guard let last = library.library.history.first?.item else { return nil }
        play(last, from: "Recently played")
        return last.title
    }

    /// Settings → Resume when the app opens: the first time the app is on screen, the last song
    /// carries on, unless something was started meanwhile, here or in another app.
    func resumeOnOpening() async {
        guard !openedOnce else { return }
        openedOnce = true
        guard player.settings.resumeOnOpen, let videoId = resumePoint?.item.videoId else { return }
        // Without a connection only a downloaded song can carry on, and needs no page.
        var ready = false
        for _ in 0..<25 where !ready && player.canStream { ready = await waitUntilReady(timeout: .seconds(1)) }
        guard player.canStream ? ready : player.downloads.contains(videoId) else { return }
        guard resumePoint != nil, playingFrom == nil, !player.isBackground,
              !AVAudioSession.sharedInstance().isOtherAudioPlaying else { return }
        if let title = resume() { player.record("Resumed by itself on opening: \(title)") }
    }

    private func resumeTrack(_ videoId: String, playlist: String?, at position: Double) {
        if playsSaved(videoId), player.playSaved(videoId) {
            if position > 3 { player.send(.seek(position)) }
        } else {
            player.play(videoId: videoId, playlistId: playlist, startAt: position)
        }
    }

    /// No song in the page: none opened yet, or iOS closed the page in the background and it came
    /// back at the last song without playing it. Between two songs it names none for a moment too,
    /// with the next one's address.
    private var nothingPlaying: Bool {
        let state = player.state
        guard state.title.isEmpty, !state.adShowing else { return false }
        guard let id = state.videoId else { return true }
        return id == player.lastPoint?.item.videoId && startingSong == nil
    }

    /// The song on its way, until the page names it (given up on after a while).
    var startingSong: MediaItem? {
        let state = player.state
        guard !state.adShowing, state.title.isEmpty || !state.settled, let id = state.videoId,
              starting?.videoId == id, Date().timeIntervalSince(startingAt) < 20 else { return nil }
        return starting
    }

    /// The last song and its place, for Resume (nil while something plays).
    var resumePoint: ResumePoint? { nothingPlaying ? player.lastPoint : nil }

    /// The last song played, offered by both players while nothing plays.
    var resumeSong: MediaItem? {
        guard nothingPlaying else { return nil }
        return player.lastPoint?.item ?? library.library.history.first?.item
    }

    /// The song's name in every player.
    var shownTitle: String {
        if player.state.adShowing { return "Skipping an ad…" }
        if let title = (resumeSong ?? nowPlayingItem)?.title, !title.isEmpty { return title }
        return player.state.title.isEmpty ? "Nothing playing" : player.state.title
    }

    var shownArtist: String {
        if player.state.adShowing { return "Muted until it ends" }
        return (resumeSong ?? nowPlayingItem)?.artist ?? player.state.artist
    }

    /// What the play button shows; an empty page can say it plays.
    var isPlaying: Bool { player.state.isPlaying && resumeSong == nil }

    /// Play on the lock screen, headphones or Control Center with nothing in the page.
    func playOffered() -> Bool {
        guard resumeSong != nil else { return false }
        return resume() != nil
    }

    /// The offered song's cover: the downloaded copy, else the web address kept with the song or
    /// its last play.
    func resumeCover(of song: MediaItem) -> URL? {
        if let saved = player.downloads.song(song.videoId), let copy = player.downloads.artworkURL(of: saved) ?? saved.artworkURL {
            return copy
        }
        if let kept = song.thumbnail, !kept.isFileURL || FileManager.default.fileExists(atPath: kept.path) { return kept }
        return library.library.history.first { $0.item.videoId == song.videoId && $0.item.thumbnail?.isFileURL == false }?.item.thumbnail
    }

    /// Play or pause in both players: with nothing played yet, the last song carries on.
    func playPause() {
        if resumeSong != nil { resume() } else { player.control(.toggle) }
    }

    /// Siri, Shortcuts and Control Center: with nothing playing, waits for the page before the last
    /// song or list carries on (a downloaded song needs no page offline).
    func remote(_ action: (MusicService) -> Void) async {
        if resumeSong != nil, player.canStream { guard await waitUntilReady() else { return } }
        action(self)
    }

    /// Plays liked songs; false when there are none.
    @discardableResult
    func playLiked(shuffled: Bool) -> Bool {
        let liked = library.library.playable(library.library.liked)
        guard !liked.isEmpty else { return false }
        let source = MediaItem.likedList(liked.count)
        if shuffled { shuffle(list: liked, name: "Liked songs", source: source) } else { play(list: liked, startingAt: 0, name: "Liked songs", source: source) }
        return true
    }

    /// Plays the liked songs by an artist; false when there are none.
    func playLiked(byArtist name: String, shuffled: Bool) -> Bool {
        let songs = library.library.playable(library.library.likedSongs(byArtist: name, id: nil))
        guard !songs.isEmpty else { return false }
        let title = "\(name): your liked songs"
        if shuffled { shuffle(list: songs, name: title) } else { play(list: songs, startingAt: 0, name: title) }
        return true
    }

    /// Plays all of a folder's songs as one list (`songs(inFolder:)`), or says it has none.
    func playFolder(_ name: String, shuffled: Bool) {
        let songs = library.library.playable(library.library.songs(inFolder: name))
        guard !songs.isEmpty else { return library.notify("No songs to play in \(name)") }
        if shuffled { shuffle(list: songs, name: name) } else { play(list: songs, startingAt: 0, name: name) }
    }

    /// Plays a bookmarked song from its moment, with the song's radio after it.
    func play(bookmark: Bookmark) {
        guard let videoId = bookmark.item.videoId else { return }
        guard player.canStream else {
            guard player.downloads.contains(videoId) else {
                library.notify("Download this song to play the bookmark offline")
                return
            }
            playDownloads(startingWith: videoId)
            player.send(.seek(bookmark.position))
            return
        }
        upNext.endContext()
        playAnyway = videoId
        player.play(videoId: videoId, playlistId: bookmark.item.radioPlaylistId, startAt: bookmark.position)
        playingFrom = "Bookmark at \(formatTime(bookmark.position))"
        syncUpNext()
    }

    /// Plays a playlist on the phone (or a smart playlist's songs now); its name, or nil when it
    /// is missing or empty.
    @discardableResult
    func playLocalPlaylist(_ id: UUID, shuffled: Bool) -> String? {
        guard let playlist = library.playlist(id) else {
            guard let smart = library.library.smartPlaylist(id) else { return nil }
            let items = library.library.songs(of: smart, now: Date(), isDownloaded: { self.player.downloads.contains($0) })
            guard !items.isEmpty else { return nil }
            if shuffled { shuffle(list: items, name: smart.name) } else { play(list: items, startingAt: 0, name: smart.name) }
            return smart.name
        }
        let items = library.library.playable(playlist.items)
        guard !items.isEmpty else { return nil }
        let source = MediaItem.phoneList(playlist)
        if shuffled { shuffle(list: items, name: playlist.name, source: source) } else { play(list: items, startingAt: 0, name: playlist.name, source: source) }
        return playlist.name
    }

    /// Plays a mix; its name, or nil when there is not enough history for it yet.
    @discardableResult
    func play(mix: MusicMix) -> String? {
        let history = library.library.history
        let now = Date()
        let picked: (name: String, items: [MediaItem])
        switch mix {
        case .timeOfDay:
            guard let found = Mixes.forThisTime(history: history, now: now) else { return nil }
            picked = (found.title, found.items)
        case .onRepeat:
            picked = ("On repeat", Mixes.onRepeat(history: history, now: now))
        case .rediscover:
            picked = ("Rediscover", Mixes.rediscover(history: history, now: now))
        case .forgotten:
            picked = ("Forgotten favourites", Mixes.forgotten(liked: library.library.liked, history: history, now: now))
        case .recent:
            picked = ("Recently played", Mixes.recentlyPlayed(history: history, limit: 50))
        case .discover:
            picked = ("Discover", discover?.items ?? [])
        case .newFinds:
            picked = ("New finds", library.library.newSongs(days: 30, now: now).map(\.item))
        case .recentlyLiked:
            picked = ("Recently liked", Mixes.recentlyLiked(library.library.liked))
        case .yearAgo:
            guard let back = library.library.yearsAgo(now: now, maxYears: 1).first else { return nil }
            picked = (back.title, back.month.songs.map(\.item).filter { $0.videoId != nil })
        }
        let name = picked.name
        let items = library.library.playable(picked.items)
        guard !items.isEmpty else { return nil }
        play(list: items, startingAt: 0, name: name)
        return name
    }

    /// Plays the songs played most over a stretch, most played first; the list's name, or nil
    /// when nothing was played then.
    @discardableResult
    func playTopSongs(_ period: TopSongsPeriod) -> String? {
        let now = Date()
        let name: String
        let songs: [MediaItem]
        switch period {
        case .lastMonth:
            name = "Your top songs, last 30 days"
            songs = ListeningStats(history: library.library.history, days: 30, now: now).topSongs.prefix(50).map(\.item)
        case .thisMonth:
            let key = MonthSummary.key(of: now, calendar: .current)
            let month = library.library.listeningMonths().first { $0.month == key }
            name = "Top songs, \(month?.title ?? "this month")"
            songs = month?.songs.map(\.item) ?? []
        case .thisYear:
            let year = Calendar.current.component(.year, from: now)
            name = "Top songs \(String(year))"
            songs = YearSummary(year: year, months: library.library.listeningMonths()).songs.map(\.item)
        case .allTime:
            name = "Top songs, all time"
            songs = YearSummary(year: nil, months: library.library.listeningMonths()).songs.map(\.item)
        }
        let items = library.library.playable(songs.filter { $0.videoId != nil })
        guard !items.isEmpty else { return nil }
        play(list: items, startingAt: 0, name: name)
        return name
    }

    /// Finds a song on YouTube Music and plays it with its radio; the song, or nil when nothing matched.
    func searchAndPlay(_ query: String) async throws -> MediaItem? {
        let songs = try await search(query, filter: .songs)
        guard let first = songs.first(where: { $0.videoId != nil }) else { return nil }
        library.recordSearch(query)
        play(first)
        return first
    }
}
