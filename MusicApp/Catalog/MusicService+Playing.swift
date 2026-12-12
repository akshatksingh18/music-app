import Foundation
import MusicCore

/// Playing: songs, lists and pages; Siri, Shortcuts and quick actions; the sleep timer; the
/// app's queue and what happens as songs start.
extension MusicService {
    // MARK: Playing

    /// Plays an item: a song with its radio, an album or playlist from its start.
    func play(_ item: MediaItem, from context: String? = nil) {
        switch item.kind {
        case .song, .video:
            guard let videoId = item.videoId else { return }
            // No connection: a saved song plays from the phone, with the other downloads after it.
            if !player.canStream {
                if player.downloads.contains(videoId) {
                    playDownloads(startingWith: videoId)
                } else {
                    player.record("No connection, and \(item.title) is not downloaded")
                }
                return
            }
            upNext.endContext()
            playAnyway = videoId
            player.play(videoId: videoId, playlistId: item.playlistId ?? item.radioPlaylistId)
            playingFrom = context ?? "\(item.title) radio"
        case .album, .playlist:
            guard let list = item.playlistId else {
                if let browseId = item.browseId { Task { await playPage(browseId, name: item.title, shuffled: false) } }
                return
            }
            upNext.endContext()
            player.play(videoId: item.videoId, playlistId: list)
            playingFrom = context ?? item.title
            library.noteList(item)
        case .artist, .unknown:
            return
        }
        syncUpNext()
    }

    /// Plays a list from the phone (liked songs, history, a playlist, a shelf) from one song on.
    /// `source` is the list itself, noted for Home's Jump back in.
    /// With no connection, only its saved songs play, from the phone.
    func play(list: [MediaItem], startingAt index: Int, name: String, source: MediaItem? = nil) {
        var tracks = list.filter { $0.videoId != nil }
        var index = index
        if !player.canStream, name != Self.downloadsName {
            guard tracks.indices.contains(index) else { return }
            tracks = tracks[index...].filter { player.downloads.contains($0.videoId) }
            index = 0
            guard !tracks.isEmpty else {
                player.record("No connection, and none of \(name) is downloaded")
                return
            }
        }
        guard tracks.indices.contains(index), let videoId = tracks[index].videoId else { return }
        playAnyway = videoId
        // The list first: a saved song reports that it started at once.
        upNext.startContext(Array(library.library.playable(Array(tracks[(index + 1)...])).prefix(300)), name: name, first: tracks[index])
        listInOrder = source?.browseId.flatMap { $0.hasPrefix("phone:") ? (id: $0, name: name) : nil }
        start(videoId: videoId, playlistId: nil)
        if let source { library.noteList(source) }
        playingFrom = name
        syncUpNext()
    }

    func shuffle(list: [MediaItem], name: String, source: MediaItem? = nil) {
        // Artists spread apart, so a shuffle does not play one artist's songs back to back.
        let shuffled = SpreadShuffle.shuffled(library.library.playable(list.filter { $0.videoId != nil }))
        play(list: shuffled, startingAt: 0, name: name, source: source)
        if smartShuffle, upNext.isPhoneList, let id = source?.browseId, id.hasPrefix("phone:") {
            mixSuggestions(into: shuffled, seeds: Array(shuffled.prefix(3)), name: name, listId: id)
        }
        listInOrder = nil
    }

    /// Shuffles an album or playlist: its page's tracks in a random order, or YouTube Music's own
    /// shuffle when the page cannot be read.
    func shufflePlay(_ item: MediaItem) {
        let browseId = item.browseId ?? item.playlistId.map { "VL" + $0 }
        Task {
            if let browseId, await playPage(browseId, name: item.title, shuffled: true) { return }
            play(item)
            try? await Task.sleep(for: .seconds(3))
            player.command("shuffle")
        }
    }

    /// Plays the tracks of an album or playlist page as a list from the phone.
    @discardableResult
    func playPage(_ browseId: String, name: String, shuffled: Bool) async -> Bool {
        let loaded: CollectionPage?
        if shuffled {
            loaded = try? await fullCollection(browseId)
        } else {
            loaded = try? await collection(browseId)
        }
        guard let page = loaded, !page.tracks.isEmpty else { return false }
        library.noteList(page.listItem(browseId: browseId))
        if shuffled {
            shuffle(list: page.tracks, name: name)
        } else if let list = page.playlistId, let first = page.tracks.first?.videoId {
            upNext.endContext()
            player.play(videoId: first, playlistId: list)
            playingFrom = name
            syncUpNext()
        } else {
            play(list: page.tracks, startingAt: 0, name: name)
        }
        return true
    }

    /// Plays a track of an album or playlist page with the rest of that list after it.
    func play(track index: Int, of page: CollectionPage, browseId: String? = nil) {
        guard page.tracks.indices.contains(index), let videoId = page.tracks[index].videoId else { return }
        if let browseId { library.noteList(page.listItem(browseId: browseId)) }
        if let list = page.playlistId {
            upNext.endContext()
            player.play(videoId: videoId, playlistId: list)
            playingFrom = page.title
            syncUpNext()
        } else {
            play(list: page.tracks, startingAt: index, name: page.title)
        }
    }

    /// Saves the song playing and everything queued after it as a playlist on the phone.
    @discardableResult
    func saveQueue(named name: String) -> UUID {
        var songs: [MediaItem] = []
        if let playing = current ?? player.state.item { songs.append(playing) }
        songs += upNext.queued
        songs += upNext.context.isEmpty ? (queuePage?.upcoming.map(\.item) ?? []) : upNext.context
        let id = library.createPlaylist(named: name)
        for song in songs { library.add(song, toPlaylist: id) }
        return id
    }

    // MARK: Siri, Shortcuts and quick actions

    /// Carries on: the song paused in the page, or the last song played. Returns its title.
    @discardableResult
    func resume() -> String? {
        let state = player.state
        if !state.title.isEmpty {
            if !state.isPlaying { player.control(.play) }
            return state.title
        }
        if let point = resumePoint, let videoId = point.item.videoId {
            playAnyway = videoId
            let nearEnd = point.item.duration.map { point.position > $0 - 8 } ?? false
            // The phone list and queue playing when the app closed come back with their song;
            // otherwise the song plays with its radio.
            if let saved = Self.loadUpNext(), saved.isPhoneList || !saved.queued.isEmpty,
               upNext.restore(saved, resuming: videoId) {
                // A phone list steps on by itself; queued songs alone come before the page's list.
                let pageList = upNext.isPhoneList ? nil : point.playlistId ?? point.item.radioPlaylistId
                player.play(videoId: videoId, playlistId: pageList, startAt: nearEnd ? 0 : point.position)
                playingFrom = upNext.contextName ?? "Where you left off"
                player.record("Resumed with \(upNext.contextName ?? "the queue") (\(upNext.queued.count + upNext.context.count) songs after)")
            } else {
                upNext.endContext()
                player.play(videoId: videoId, playlistId: point.playlistId ?? point.item.radioPlaylistId, startAt: nearEnd ? 0 : point.position)
                playingFrom = "Where you left off"
            }
            syncUpNext()
            return point.item.title
        }
        guard let last = library.library.history.first?.item else { return nil }
        play(last, from: "Recently played")
        return last.title
    }

    /// The song playing when the app last closed, for Resume (nil once something plays).
    var resumePoint: ResumePoint? {
        player.state.title.isEmpty ? savedResumePoint : nil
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

    /// Plays a playlist on the phone; its name, or nil when it is missing or empty.
    @discardableResult
    func playLocalPlaylist(_ id: UUID, shuffled: Bool) -> String? {
        guard let playlist = library.playlist(id) else { return nil }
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
        }
        let name = picked.name
        let items = library.library.playable(picked.items)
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

    // MARK: Sleep timer

    /// Pauses at a time, after a number of songs or at the end of the phone list playing
    /// (`SleepCountdown`); nil turns the timer off.
    func setSleepTimer(_ timer: SleepTimer?) {
        sleepTask?.cancel()
        sleepTimer = timer
        sleepSongsLeft = nil
        guard let timer else { return }
        let start: SleepCountdown?
        switch timer {
        case .at: start = nil
        case .songs(let count): start = SleepCountdown(.songs(count), trackKey: songKey(player.state))
        case .endOfList: start = SleepCountdown(.endOfList, trackKey: songKey(player.state))
        }
        if case .songs = timer { sleepSongsLeft = start?.songsLeft }
        sleepTask = Task { [weak self] in
            var countdown = start
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                guard let self, !Task.isCancelled else { return }
                let now = Date()
                let state = player.state
                let due: Bool
                if case .at(let date) = timer {
                    due = now >= date
                } else if var running = countdown {
                    let nearEnd = state.duration > 0 && !state.adShowing && player.position(at: now) >= state.duration - 1.2
                    let lastInList = upNext.isPhoneList && upNext.next == nil && state.repeatMode != "all"
                    due = running.due(trackKey: songKey(state), nearEnd: nearEnd, isLastInList: lastInList)
                    countdown = running
                    if case .songs = running.goal, sleepSongsLeft != running.songsLeft { sleepSongsLeft = running.songsLeft }
                } else {
                    due = false
                }
                if due {
                    if state.isPlaying { player.control(.pause) }
                    sleepTimer = nil
                    sleepSongsLeft = nil
                    return
                }
            }
        }
    }

    /// The song playing for the sleep countdown; empty between songs and during ads.
    private func songKey(_ state: PlaybackState) -> String {
        state.title.isEmpty || state.adShowing ? "" : state.trackKey
    }

    func startRadio(_ item: MediaItem) {
        guard let radio = item.radioPlaylistId else { return }
        var seed = item
        seed.playlistId = radio
        play(seed, from: "\(item.title) radio")
    }

    /// The song playing, with its artist and album links once they loaded (player and mini player menus).
    var nowPlayingItem: MediaItem? {
        guard let item = player.state.item else { return nil }
        if let current, current.videoId == item.videoId {
            var merged = current
            merged.thumbnail = item.thumbnail ?? current.thumbnail
            return merged
        }
        return item
    }

    func playNext(_ item: MediaItem) {
        guard item.videoId != nil else { return }
        upNext.playNext(item)
        syncUpNext()
    }

    func addToQueue(_ item: MediaItem) {
        guard item.videoId != nil else { return }
        upNext.add(item)
        syncUpNext()
    }

    func removeQueued(at offsets: IndexSet) {
        upNext.removeQueued(at: offsets)
        syncUpNext()
    }

    func moveQueued(from source: IndexSet, to destination: Int) {
        upNext.moveQueued(from: source, to: destination)
        syncUpNext()
    }

    func clearQueued() {
        upNext.clearQueued()
        syncUpNext()
    }

    /// Jumps to a song further down the page's queue.
    func play(entry: QueueEntry) {
        guard let videoId = entry.item.videoId else { return }
        player.play(videoId: videoId, playlistId: queuePage?.playlistId ?? player.state.playlistId)
    }

    /// Jumps to a song further down the phone list playing.
    func playContext(at index: Int) {
        let rest = upNext.context
        guard rest.indices.contains(index) else { return }
        play(list: rest, startingAt: index, name: upNext.contextName ?? playingFrom ?? "Your list")
    }

    /// Sends the next queued song to the page (after every change and every page load).
    /// A new song started: hidden songs are skipped (unless chosen directly); the rest become the
    /// song Previous steps back from.
    func trackStarted(_ item: MediaItem) {
        if library.isBlocked(item), item.videoId != playAnyway {
            player.record(library.isHidden(item.videoId) ? "Skipped a hidden song" : "Skipped a hidden artist's song")
            player.control(.next)
            return
        }
        upNext.nowPlaying(item)
        saveUpNext()
        noteListProgress(item)
        if !isPrivate { scrobbler.playingNow(item) }
        if isPrivate { setPrivate(true) }
        loopPhoneListIfRepeating()
    }

    /// Keeps the song a phone list playing in order is at; its last song forgets the list (Play
    /// starts it again from the top).
    private func noteListProgress(_ item: MediaItem) {
        guard let list = listInOrder, upNext.contextName == list.name, let videoId = item.videoId else { return }
        if upNext.context.isEmpty {
            listProgress.forget(list.id)
        } else {
            listProgress.played(videoId, inList: list.id)
        }
        listProgress.save()
    }

    /// The song played long enough to count: into history, unless private or hidden.
    func listened(_ item: MediaItem) {
        guard !isPrivate, !library.isBlocked(item) else { return }
        library.recordPlay(item)
    }

    /// Previous in a phone list: back to the start after three seconds in, else the song before.
    /// Elsewhere the page's own Previous runs (false).
    func previousInPhoneList() -> Bool {
        guard upNext.isPhoneList else { return false }
        if player.position(at: Date()) > 3 {
            player.send(.seek(0))
            return true
        }
        guard let before = upNext.stepBack(), let videoId = before.videoId else {
            player.send(.seek(0))
            return true
        }
        playAnyway = videoId
        start(videoId: videoId, playlistId: nil)
        syncUpNext()
        return true
    }

    /// Shuffle: the rest of a phone list when one plays, else the page's own queue.
    func shuffleUpcoming() {
        if upNext.isPhoneList, !upNext.context.isEmpty {
            upNext.shuffleContext()
            syncUpNext()
            player.record("Shuffled the rest of \(upNext.contextName ?? "the list")")
        } else {
            player.command("shuffle")
        }
    }

    /// Repeat all in a phone list: starts it again once its last song is playing.
    func loopPhoneListIfRepeating() {
        guard player.state.repeatMode == "all", upNext.loopIfFinished() else { return }
        syncUpNext()
    }

    /// A private session: songs played are not added to history (so not to stats or mixes
    /// either). It ends six hours after the last song, or when turned off.
    func setPrivate(_ on: Bool) {
        privateUntil = on ? Date().addingTimeInterval(6 * 3600) : nil
        UserDefaults.standard.set(privateUntil, forKey: "privateUntil")
    }

    func syncUpNext() {
        player.setUpNext(upNext.next)
        saveUpNext()
    }

    private static let upNextKey = "upNext"

    /// The phone list and queue, saved for Resume after a relaunch.
    func saveUpNext() {
        if let data = try? JSONEncoder().encode(upNext) { UserDefaults.standard.set(data, forKey: Self.upNextKey) }
    }

    static func loadUpNext() -> UpNext? {
        UserDefaults.standard.data(forKey: upNextKey).flatMap { try? JSONDecoder().decode(UpNext.self, from: $0) }
    }

    func upNextStarted(_ videoId: String) {
        upNext.started(videoId)
        loopPhoneListIfRepeating()
        syncUpNext()
    }

    // MARK: Saved songs

    static let downloadsName = "Downloads"

    /// Whether a song plays from its saved file: while Downloads plays, or with no connection.
    func playsSaved(_ videoId: String) -> Bool {
        player.downloads.contains(videoId) && (upNext.contextName == Self.downloadsName || !player.canStream)
    }

    /// Starts one song: from its saved file when `playsSaved`, else in the page.
    func start(videoId: String, playlistId: String?) {
        if playsSaved(videoId) {
            player.playSaved(videoId)
        } else {
            player.play(videoId: videoId, playlistId: playlistId)
        }
    }

    /// Plays the downloads from the phone, from one of them or shuffled.
    func playDownloads(startingWith videoId: String? = nil, shuffled: Bool = false) {
        var items = player.downloads.items
        if shuffled { items.shuffle() }
        if let videoId, let index = items.firstIndex(where: { $0.videoId == videoId }) {
            items = Array(items[index...] + items[..<index])
        }
        play(list: items, startingAt: 0, name: Self.downloadsName)
    }

    /// A saved song ended, or Next was pressed during one: the next song of the queue or list
    /// (with no connection, the next one that is saved); at the end of the list, stop there.
    func nextAfterSaved() {
        while let next = upNext.next, let videoId = next.videoId {
            upNext.started(videoId)
            if library.isBlocked(next) { continue }
            if playsSaved(videoId) || player.canStream {
                playAnyway = videoId
                start(videoId: videoId, playlistId: nil)
                syncUpNext()
                return
            }
        }
    }
}
