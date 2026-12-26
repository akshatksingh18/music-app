import Foundation
import MusicCore

/// The songs after the queued ones: a phone list, or YouTube Music's own queue. The page has no
/// way to shuffle its queue on and off, edit it or say it is shuffled, so the first such change
/// makes the list the app's (`UpNext.takeOver`), which plays it like a phone list from then on.
extension MusicService {
    // MARK: What plays after

    /// The page's queue is what plays next: the app has no list of its own, or it ran out.
    var pageOwnsQueue: Bool { upNext.context.isEmpty && !player.playsSavedFile }

    /// The songs after the queued ones, whoever plays them.
    var afterQueue: [MediaItem] {
        pageOwnsQueue ? queuePage?.upcoming.map(\.item) ?? [] : upNext.context
    }

    /// The songs before and after the one playing, for the covers beside the player's.
    var neighbours: (previous: MediaItem?, next: MediaItem?) {
        guard resumeSong == nil, !player.state.adShowing, player.state.videoId != nil else { return (nil, nil) }
        return (upNext.isPhoneList ? upNext.previous.last : queuePage?.earlier.last?.item, upNext.queued.first ?? afterQueue.first)
    }

    /// The radio's tunings for the queue's chips; empty for other lists.
    var tunings: [RadioTuning] {
        if pageOwnsQueue { return queuePage?.tunings ?? [] }
        return upNext.isRadio ? radioChips : []
    }

    /// Makes the page's queue the app's list, in the same order; true when the app has a list.
    @discardableResult
    func ownQueue() -> Bool {
        guard pageOwnsQueue else { return true }
        guard let page = queuePage, let current = page.current,
              !page.upcoming.isEmpty || (player.repeatMode == "all" && !page.earlier.isEmpty) else { return upNext.isPhoneList }
        upNext.takeOver(before: page.earlier.map(\.item), current: current, after: page.upcoming.map(\.item),
                        name: playingFrom ?? "YouTube Music", playlistId: page.playlistId)
        radioChips = page.tunings
        listInOrder = nil
        player.record("The app plays \(playingFrom ?? "the queue") itself from here (\(page.upcoming.count) songs)")
        return true
    }

    /// Tap: plays a song further down, the ones before it left out.
    func playAfter(at index: Int, item: MediaItem) {
        guard pageOwnsQueue else { return playContext(at: index, item: item) }
        guard let entry = queuePage?.upcoming.dropFirst(index).first, entry.item.id == item.id else { return }
        play(entry: entry)
    }

    /// Swipe left: the song leaves the queue (Undo puts it back).
    func removeAfter(at index: Int, item: MediaItem) {
        ownQueue()
        let before = upNext
        guard upNext.removeContext(at: index, expecting: item.id) else { return }
        syncUpNext()
        library.notify("Removed \(item.title)") { [weak self] in
            self?.upNext.undo(to: before, item: item)
            self?.syncUpNext()
        }
    }

    /// Swipe right: the song moves to the top of the queue.
    func queueAfter(at index: Int, item: MediaItem) {
        ownQueue()
        guard upNext.queueFromContext(at: index, expecting: item.id) else { return }
        syncUpNext()
        library.notify("\(item.title) plays next")
    }

    /// A drag by the three bars.
    func moveAfter(from source: IndexSet, to destination: Int) {
        ownQueue()
        upNext.moveContext(from: source, to: destination)
        listInOrder = nil
        syncUpNext()
    }

    // MARK: Shuffle

    /// On: the rest plays shuffled. Off: the list carries on in its own order from this song.
    func toggleShuffle() {
        if upNext.isShuffled {
            smartShuffleTask?.cancel()
            upNext.unshuffleContext()
            if let id = upNext.sourceID, let name = upNext.contextName { listInOrder = (id, name) }
            loopPhoneListIfRepeating(last: player.state.videoId)
            syncUpNext()
            player.record("Shuffle off")
            return
        }
        guard ownQueue() else {
            // The page's queue is still on its way.
            Task {
                await loadQueue()
                if ownQueue() { shuffleRest() } else { library.notify("Nothing after this song to shuffle yet") }
            }
            return
        }
        shuffleRest()
    }

    /// Shuffle again: the rest in another random order; off still brings the list's own back.
    func shuffleAgain() {
        guard upNext.isShuffled else { return }
        upNext.shuffleContext()
        syncUpNext()
        library.notify("Shuffled again")
    }

    private func shuffleRest() {
        guard !upNext.isShuffled else { return }
        listInOrder = nil
        upNext.shuffleContext()
        syncUpNext()
        player.record("Shuffled the rest of \(upNext.contextName ?? "the list")")
    }

    // MARK: Repeat

    /// Repeat all in a phone list: starts it again once its last song is playing.
    func loopPhoneListIfRepeating(last: String?) {
        guard player.state.repeatMode == "all", upNext.loopIfFinished(last: last) else { return }
        syncUpNext()
    }

    /// Repeat was turned on or off, or a list of the page's arrived while Repeat all is on: the
    /// page does not repeat its own, so the app takes it over.
    func repeatChanged() {
        if player.state.repeatMode == "all" {
            if ownQueue() { syncUpNext() }
            loopPhoneListIfRepeating(last: player.state.videoId)
        } else {
            upNext.unloop()
            syncUpNext()
        }
    }

    // MARK: More of a list

    /// The app's list came from YouTube Music and runs low: asks for the songs after its last.
    func refillIfNeeded() {
        guard upNext.needsMore, refillTask == nil, player.canStream, let tail = upNext.tail,
              !(upNext.isRadio && player.state.repeatMode == "all") else { return }
        refillTask = Task { [weak self] in
            guard let self else { return }
            let page = try? await nextPage(videoId: tail.lastVideoId, playlistId: tail.playlistId, params: tail.params)
            refillTask = nil
            // Without an answer the next song asks again.
            guard let page, upNext.tail == tail else { return }
            upNext.extend(with: page.upcoming.map(\.item))
            loopPhoneListIfRepeating(last: player.state.videoId)
            player.setUpNext(upNext.next)
            saveUpNext()
        }
    }

    private func nextPage(videoId: String, playlistId: String, params: String?) async throws -> QueuePage? {
        var body: [String: Any] = ["videoId": videoId, "playlistId": playlistId, "isAudioOnly": true]
        if let params { body["params"] = params }
        return try await fetch("next", body) { CatalogParser.queue(in: $0) }
    }

    // MARK: Tune this radio

    /// A chip over the queue (Popular, Deep cuts…): the song carries on, that kind of songs after
    /// it. The page ignores being asked for the song it plays, so the app fetches the list and
    /// plays it itself.
    func tune(_ tuning: RadioTuning) {
        guard player.canStream, !tuning.isSelected, let videoId = player.state.videoId else { return }
        let chips = tunings
        guard ownQueue() else { return }
        radioChips = chips.map { chip in
            var chip = chip
            chip.isSelected = chip.id == tuning.id
            return chip
        }
        tuneTask?.cancel()
        tuneTask = Task {
            let page = try? await nextPage(videoId: videoId, playlistId: tuning.playlistId, params: tuning.params)
            guard !Task.isCancelled else { return }
            let playing = player.state.videoId
            let songs = library.library.playable((page?.entries ?? []).map(\.item).filter {
                $0.videoId != nil && $0.videoId != videoId && $0.videoId != playing
            })
            guard !songs.isEmpty, upNext.isRadio else {
                radioChips = chips
                library.notify("\(tuning.title) did not load")
                return
            }
            upNext.replaceRest(with: songs, playlistId: tuning.playlistId, params: tuning.params)
            syncUpNext()
            player.record("Radio tuned to \(tuning.title): \(songs.count) songs")
        }
    }

    // MARK: Launch

    /// On screen: a queue launch could not read (before the first unlock) is read now.
    func readUpNextAgain() {
        guard upNext == UpNext(), let saved = Self.loadUpNext() else { return }
        upNext = saved
        player.setUpNext(upNext.next)
    }
}
