import Foundation
import MusicCore

/// Playing: songs, lists and pages; the sleep timer; the app's queue and what happens as songs
/// start. Siri, Shortcuts and quick actions: `+Shortcuts`.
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
            starting = item
            queuePage = nil
            player.play(videoId: videoId, playlistId: item.playlistId ?? item.radioPlaylistId)
            playingFrom = context ?? "\(item.title) radio"
        case .album where item.browseId != nil && item.playlistId != nil && player.canStream:
            // Through its page, which knows the album's own recordings; else the list itself.
            let before = (chosen: playAnyway, from: playingFrom)
            Task {
                if await playPage(item.browseId ?? "", name: context ?? item.title, shuffled: false, unless: {
                    playAnyway != before.chosen || playingFrom != before.from
                }) { return }
                var list = item
                list.browseId = nil
                play(list, from: context)
                noteSource(item)
            }
            return
        case .album, .playlist:
            guard let list = item.playlistId else {
                if let browseId = item.browseId { Task { await playPage(browseId, name: item.title, shuffled: false) } }
                return
            }
            queuePage = nil
            starting = nil
            upNext.endContext()
            player.play(videoId: item.videoId, playlistId: list)
            playingFrom = context ?? item.title
            noteSource(item)
            if !isPrivate { library.noteList(item) }
        case .artist, .unknown:
            return
        }
        syncUpNext()
    }

    /// Plays a list from the phone (liked songs, history, a playlist, a shelf) from one song on.
    /// `source` is the list itself, noted for Home's Jump back in.
    /// With no connection, only its saved songs play, from the phone.
    func play(list: [MediaItem], startingAt index: Int, name: String, source: MediaItem? = nil,
              savedFiles: Bool = false, inOrder: Bool = true, shuffled: Bool = false, order: [MediaItem] = []) {
        var tracks = list.filter { $0.videoId != nil }
        // Songs that are not available count no place.
        var index = list.prefix(max(0, index)).filter { $0.videoId != nil }.count
        if !player.canStream || savedFiles {
            guard tracks.indices.contains(index) else { return }
            tracks = tracks[index...].filter { player.downloads.contains($0.videoId) }
            index = 0
            guard !tracks.isEmpty else {
                player.record("No connection, and none of \(name) is downloaded")
                return
            }
        }
        guard tracks.indices.contains(index), let videoId = tracks[index].videoId else { return }
        smartShuffleTask?.cancel()
        playAnyway = videoId
        starting = tracks[index]
        // The list first: a saved song reports that it started at once.
        let phoneID = source?.browseId.flatMap { $0.hasPrefix("phone:") ? $0 : nil }
        upNext.startContext(Array(library.library.playable(Array(tracks[(index + 1)...])).prefix(UpNext.listLimit)),
                            name: name, first: tracks[index], sourceID: phoneID, usesSavedFiles: savedFiles, shuffled: shuffled,
                            order: order)
        listInOrder = inOrder ? phoneID.map { (id: $0, name: name) } : nil
        start(videoId: videoId, playlistId: nil)
        if let source, !isPrivate, !library.library.keepsPlayPrivate(tracks[index], inList: phoneID) {
            library.noteList(source)
        }
        playingFrom = name
        if let source { noteSource(source) }
        syncUpNext()
    }

    func shuffle(list: [MediaItem], name: String, source: MediaItem? = nil) {
        // Artists spread apart, so a shuffle does not play one artist's songs back to back.
        let order = library.library.playable(list.filter { $0.videoId != nil })
        let shuffled = SpreadShuffle.shuffled(order)
        play(list: shuffled, startingAt: 0, name: name, source: source, inOrder: false, shuffled: true, order: order)
        if smartShuffle, player.canStream, let id = source?.browseId, id == upNext.sourceID {
            mixSuggestions(into: shuffled, seeds: Array(shuffled.prefix(3)), name: name, listId: id)
        }
    }

    /// Shuffles an album or playlist: its page's tracks in a random order, or YouTube Music's own
    /// shuffle when the page cannot be read.
    func shufflePlay(_ item: MediaItem) {
        let browseId = item.browseId ?? item.playlistId.map { "VL" + $0 }
        Task {
            if let browseId, await playPage(browseId, name: item.title, shuffled: true) { return }
            play(item)
            try? await Task.sleep(for: .seconds(3))
            await loadQueue()
            if !upNext.isShuffled { toggleShuffle() }
        }
    }

    /// Plays the tracks of an album or playlist page. `unless` is asked once the page is here:
    /// true when something else started meanwhile, which then plays on.
    @discardableResult
    func playPage(_ browseId: String, name: String, shuffled: Bool, unless changed: () -> Bool = { false }) async -> Bool {
        let loaded: CollectionPage?
        if shuffled {
            loaded = try? await fullCollection(browseId)
        } else {
            loaded = try? await collection(browseId)
        }
        if changed() { return true }
        guard let page = loaded, !page.tracks.isEmpty else { return false }
        if !isPrivate { library.noteList(page.listItem(browseId: browseId)) }
        if shuffled {
            shuffle(list: page.tracks, name: name)
        } else if !page.playsOwnTracks, let list = page.playlistId, let first = page.tracks.first?.videoId {
            upNext.endContext()
            player.play(videoId: first, playlistId: list)
            playingFrom = name
            syncUpNext()
        } else {
            play(list: page.tracks, startingAt: 0, name: name)
        }
        noteSource(page.listItem(browseId: browseId))
        return true
    }

    /// Plays a track of an album or playlist page with the rest of that list after it.
    func play(track index: Int, of page: CollectionPage, browseId: String? = nil) {
        guard page.tracks.indices.contains(index), let videoId = page.tracks[index].videoId else { return }
        if !isPrivate, let browseId { library.noteList(page.listItem(browseId: browseId)) }
        if !page.playsOwnTracks, let list = page.playlistId {
            upNext.endContext()
            player.play(videoId: videoId, playlistId: list)
            playingFrom = page.title
            syncUpNext()
        } else {
            play(list: page.tracks, startingAt: index, name: page.title)
        }
        if let browseId { noteSource(page.listItem(browseId: browseId)) }
    }

    /// Match the sections in Queue when previewing or saving what plays next.
    func upcoming(_ count: Int = .max) -> [MediaItem] {
        if !upNext.context.isEmpty || player.playsSavedFile { return upNext.upcoming(count) }
        let page = queuePage?.upcoming.map(\.item) ?? []
        return Array((upNext.queued + page).prefix(max(0, count)))
    }

    /// Saves the song playing and everything queued after it as a playlist on the phone.
    @discardableResult
    func saveQueue(named name: String) -> UUID {
        var songs: [MediaItem] = []
        if let playing = nowPlayingItem { songs.append(playing) }
        songs += upcoming()
        // A copy of the queue, like the other Save as playlist actions (it likes nothing).
        return library.createPlaylist(named: name, items: songs)
    }

    // MARK: Sleep timer

    /// Pauses at a time, after a number of songs or at the end of the phone list playing
    /// (`SleepCountdown`); nil turns the timer off.
    func setSleepTimer(_ timer: SleepTimer?) {
        sleepTask?.cancel()
        sleepTimer = timer
        sleepSongsLeft = nil
        guard let timer else {
            // The bedtime timer stays off for the night (`Bedtime`).
            UserDefaults.standard.set(Date(), forKey: BedtimeSettings.turnedOffKey)
            return
        }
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
                    let lastInList = upNext.isPhoneList && upNext.next == nil && upNext.tail == nil && state.repeatMode != "all"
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
        guard let item = player.state.item else {
            // Between two songs: the one on its way, not the last one's names with its ID.
            if let startingSong { return startingSong }
            guard !player.state.adShowing, let current, current.videoId == player.state.videoId else { return nil }
            return resumeSong == nil ? current : nil
        }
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
        library.notify("\(item.title) plays next", opensQueue: true)
    }

    func addToQueue(_ item: MediaItem) {
        guard item.videoId != nil else { return }
        upNext.add(item)
        syncUpNext()
        library.notify("Added \(item.title) to queue", opensQueue: true)
    }

    func removeQueued(at offsets: IndexSet) {
        let earlier = upNext.queued
        upNext.removeQueued(at: offsets)
        syncUpNext()
        let gone = offsets.filter { $0 < earlier.count }
        guard let first = gone.first else { return }
        library.notify("Removed \(gone.count == 1 ? earlier[first].title : Self.songs(gone.count))") { [weak self] in
            self?.restoreQueued(earlier)
        }
    }

    /// Tap one manual addition to hear it now, leaving all other additions in order.
    func playQueued(at index: Int, item: MediaItem) {
        guard let id = item.videoId, player.canStream || player.downloads.contains(id),
              upNext.takeQueued(at: index, expecting: id) != nil else { return }
        playAnyway = id
        starting = item
        start(videoId: id, playlistId: nil)
        syncUpNext()
    }

    func moveQueued(from source: IndexSet, to destination: Int) {
        upNext.moveQueued(from: source, to: destination)
        syncUpNext()
    }

    func clearQueued() {
        let earlier = upNext.queued
        upNext.clearQueued()
        syncUpNext()
        library.notify("Cleared \(MusicService.songs(earlier.count)) from the queue") { [weak self] in
            self?.restoreQueued(earlier)
        }
    }

    func restoreQueued(_ earlier: [MediaItem]) {
        upNext.restoreQueued(earlier)
        syncUpNext()
    }

    /// Jumps to a song further down the page's queue.
    func play(entry: QueueEntry) {
        guard let videoId = entry.item.videoId else { return }
        upNext.endContext()
        starting = entry.item
        player.play(videoId: videoId, playlistId: queuePage?.playlistId ?? player.state.playlistId)
        syncUpNext()
    }

    /// Jumps to a song further down the phone list playing.
    func playContext(at index: Int, item: MediaItem) {
        guard let id = item.videoId, player.canStream || player.downloads.contains(id),
              upNext.jump(to: index, expecting: id) != nil else { return }
        playAnyway = id
        starting = item
        start(videoId: id, playlistId: nil)
        syncUpNext()
    }

    /// A new song started: hidden songs are skipped (unless chosen directly); the rest become the
    /// song Previous steps back from.
    func trackStarted(_ item: MediaItem) {
        if library.isBlocked(item), item.videoId != playAnyway {
            player.record(library.isHidden(item.videoId) ? "Skipped a hidden song" : "Skipped a hidden artist's song")
            player.control(.next)
            return
        }
        noteSkip(before: item)
        upNext.nowPlaying(item)
        saveUpNext()
        noteListProgress(item)
        if !isPrivate, !playsPrivately(item) { scrobbler.playingNow(item) }
        if isPrivate { setPrivate(true) }
        loopPhoneListIfRepeating(last: item.videoId)
        startBedtimeTimer()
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
        if !listProgressUnread { listProgress.save() }
    }

    /// On screen: progress launch could not read is read now, with the songs noted since.
    func readListProgressAgain() {
        guard listProgressUnread else { return }
        listProgressUnread = false
        if let saved = ListProgress.saved() { listProgress = listProgress.recovered(saved) }
        listProgress.save()
    }

    /// The song played long enough to count: into history, unless private or hidden.
    func listened(_ item: MediaItem) {
        if lastStarted?.item.videoId == item.videoId { lastStarted?.counted = true }
        guard !isPrivate, !library.isBlocked(item), !playsPrivately(item) else { return }
        library.recordPlay(item, from: playingFrom)
    }

    /// A new song started: the one before it, left before it counted, was skipped (not in a
    /// private session or list; the same song again, as a reload or Repeat one, is no skip).
    private func noteSkip(before item: MediaItem) {
        if let last = lastStarted, last.item.videoId == item.videoId { return }
        if let last = lastStarted, !last.counted, !last.quiet { library.recordSkip(last.item) }
        lastStarted = (item, false, isPrivate || playsPrivately(item))
    }

    /// The song keeps its plays private, or is one of a private phone list's own, playing from
    /// that list (not after it ends).
    func playsPrivately(_ item: MediaItem) -> Bool {
        if library.library.isPrivateSong(item.videoId) { return true }
        return library.library.keepsPlayPrivate(item, inList: upNext.sourceID)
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
        starting = before
        start(videoId: videoId, playlistId: nil)
        syncUpNext()
        return true
    }

    /// A private session: songs played are not added to history (so not to stats or mixes
    /// either). It ends six hours after the last song, or when turned off.
    func setPrivate(_ on: Bool) {
        privateUntil = on ? Date().addingTimeInterval(6 * 3600) : nil
        UserDefaults.standard.set(privateUntil, forKey: Self.privateUntilKey)
    }

    func syncUpNext() {
        player.setUpNext(upNext.next)
        saveUpNext()
        refillIfNeeded()
    }

    private static let upNextKey = "upNext"

    /// The phone list and queue, saved for Resume after a relaunch.
    func saveUpNext() {
        // Nothing yet this launch: whatever is saved stays for Resume.
        guard upNext != UpNext() else { return }
        if let data = try? JSONEncoder().encode(upNext) { UserDefaults.standard.set(data, forKey: Self.upNextKey) }
    }

    static func loadUpNext() -> UpNext? {
        UserDefaults.standard.data(forKey: upNextKey).flatMap { try? JSONDecoder().decode(UpNext.self, from: $0) }
    }

    func upNextStarted(_ videoId: String) {
        if upNext.next?.videoId == videoId { starting = upNext.next }
        upNext.started(videoId)
        loopPhoneListIfRepeating(last: videoId)
        syncUpNext()
    }

    // MARK: Saved songs

    /// Whether a song plays from its saved file: while Downloads plays, or with no connection.
    func playsSaved(_ videoId: String) -> Bool {
        player.downloads.contains(videoId) && (upNext.usesSavedFiles || !player.canStream)
    }

    /// Starts one song: from its saved file when `playsSaved`, else in the page.
    func start(videoId: String, playlistId: String?) {
        if playsSaved(videoId) {
            player.playSaved(videoId)
        } else if playlistId == nil, !player.playsSavedFile, let playing = player.state.item, playing.videoId == videoId {
            // Already the song in the page, which would ignore being asked for it again.
            player.send(.seek(0))
            player.control(.play)
            upNext.nowPlaying(playing)
        } else {
            player.play(videoId: videoId, playlistId: playlistId)
        }
    }

    /// Plays the downloads from the phone, from one of them or shuffled.
    func playDownloads(startingWith videoId: String? = nil, shuffled: Bool = false, within shown: [MediaItem]? = nil) {
        var items = shown ?? player.downloads.items
        if videoId == nil { items = library.library.playable(items) }
        let order = items
        if shuffled { items = SpreadShuffle.shuffled(items) }
        if let videoId, let index = items.firstIndex(where: { $0.videoId == videoId }) {
            items = Array(items[index...] + items[..<index])
        }
        play(list: items, startingAt: 0, name: "Downloads", savedFiles: true, shuffled: shuffled, order: order)
    }

    /// A saved song ended, or Next was pressed during one: the next song of the queue or list
    /// (with no connection, the next one that is saved); at the end of the list, stop there.
    func nextAfterSaved() {
        while let next = upNext.next, let videoId = next.videoId {
            upNext.started(videoId)
            if library.isBlocked(next) { continue }
            if playsSaved(videoId) || player.canStream {
                playAnyway = videoId
                starting = next
                start(videoId: videoId, playlistId: nil)
                syncUpNext()
                return
            }
        }
    }
}
