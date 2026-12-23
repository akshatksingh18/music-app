import Foundation
import MusicCore

/// Finding music: playlist suggestions, followed artists' releases and the Spotify import.
extension MusicService {
    // MARK: Discovery

    /// Songs to add to a phone playlist: YouTube Music's radios for up to three of its songs,
    /// taken in turn, without songs already in it or hidden.
    func playlistSuggestions(for playlist: LocalPlaylist) async throws -> [MediaItem] {
        try await radioSuggestions(seeds: PlaylistSuggestions.seeds(playlist.items), excluding: Set(playlist.items.compactMap(\.videoId)))
    }

    /// The seeds' radios taken in turn, without the songs excluded or hidden.
    func radioSuggestions(seeds: [MediaItem], excluding: Set<String>, limit: Int = 10) async throws -> [MediaItem] {
        var radios: [[MediaItem]] = []
        var lastError: Error?
        for seed in seeds {
            guard let id = seed.videoId else { continue }
            do {
                let page = try await fetch("next", ["videoId": id, "playlistId": "RDAMVM" + id, "isAudioOnly": true]) {
                    CatalogParser.queue(in: $0)
                }
                if let page { radios.append(page.upcoming.map(\.item)) }
            } catch {
                lastError = error
            }
        }
        if radios.isEmpty, let lastError { throw lastError }
        let exclude = excluding.union(library.library.unsuggestableIds)
        let known = library.library
        return PlaylistSuggestions.pick(from: radios.map { known.suggestable(known.playable($0)) }, excluding: exclude, limit: limit)
    }

    /// A radio grown from several songs (a playlist, or songs picked in a list): new songs from
    /// the radios of up to four of them, taken in turn. Left alone if other music was chosen
    /// while it was being made.
    func startRadio(from songs: [MediaItem], name: String) {
        guard player.canStream else { return library.notify("A radio needs a connection") }
        let seeds = Array(library.library.playable(songs.filter { $0.videoId != nil }).shuffled().prefix(4))
        guard !seeds.isEmpty else { return library.notify("No songs to start a radio from") }
        library.notify("Making \(name)…")
        let before = (chosen: playAnyway, from: playingFrom)
        radioTask?.cancel()
        radioTask = Task { [weak self] in
            guard let self else { return }
            let found = (try? await radioSuggestions(seeds: seeds, excluding: Set(songs.compactMap(\.videoId)), limit: 60)) ?? []
            guard !Task.isCancelled, playAnyway == before.chosen, playingFrom == before.from else { return }
            guard !found.isEmpty else { return library.notify("No radio for these songs right now") }
            play(list: found, startingAt: 0, name: name)
        }
    }

    /// Don't suggest: marks or unmarks a song; a marked one leaves this week's Discover at once.
    func toggleDontSuggest(_ item: MediaItem) {
        library.toggleUnsuggested(item)
        if library.library.isUnsuggested(item.videoId) {
            discover?.items.removeAll { $0.videoId == item.videoId }
        }
    }

    /// Don't suggest this artist: marks or unmarks it; its songs leave this week's Discover at once.
    func toggleDontSuggestArtist(_ name: String, id: String?, thumbnail: URL?) {
        library.toggleUnsuggestedArtist(name, id: id, thumbnail: thumbnail)
        if let items = discover?.items { discover?.items = library.library.suggestable(items) }
    }

    /// Makes this week's Discover mix once (three radio requests): new songs only, none heard
    /// or liked on the phone before. Kept for the week while the app runs. `fresh` (New picks)
    /// makes it again from the next three top songs, leaving out the songs it had; `leading`
    /// (Grow Discover from this) puts that song first.
    func loadDiscover(fresh: Bool = false, from leading: MediaItem? = nil) async {
        let now = Date()
        let week = Mixes.discoverWeek(now: now)
        guard fresh || discover?.week != week, player.canStream, !discoverBusy else { return }
        discoverBusy = true
        defer { discoverBusy = false }
        let round = fresh && discover?.week == week ? (discover?.round ?? 0) + 1 : 0
        let seeds = Mixes.discoverSeeds(history: library.library.history, now: now, round: round, leading: leading)
        var excluded = library.library.knownSongIds
        if fresh { excluded.formUnion((discover?.items ?? []).compactMap { $0.videoId }) }
        if let id = leading?.videoId { excluded.insert(id) }
        guard !seeds.isEmpty,
              let found = try? await radioSuggestions(seeds: seeds, excluding: excluded, limit: Mixes.discoverSize),
              !found.isEmpty
        else {
            if fresh { library.notify("No new picks right now") }
            return
        }
        discover = (week, found, seeds, round)
        if fresh { library.notify("Discover has \(found.count) new picks") }
    }

    // MARK: Smart shuffle

    /// After a shuffle of liked songs or a phone playlist starts: suggestions from the radios of
    /// its first three songs, mixed in one after every three songs (`SmartShuffle`).
    func mixSuggestions(into list: [MediaItem], seeds: [MediaItem], name: String, listId: String) {
        smartShuffleTask?.cancel()
        smartShuffleTask = Task { [weak self] in
            guard let self else { return }
            let exclude = Set(list.compactMap(\.videoId))
            guard let found = try? await radioSuggestions(seeds: seeds, excluding: exclude, limit: SmartShuffle.limit),
                  !Task.isCancelled, upNext.sourceID == listId, upNext.contextName == name else { return }
            let added = upNext.mixIn(found)
            guard added > 0 else { return }
            syncUpNext()
            player.record("Smart shuffle: \(added) suggested songs in \(name)")
        }
    }

    /// Whether + in the queue can keep a suggestion (the list mixed into is on the phone).
    var canKeepSuggestions: Bool { smartShuffleList?.id.hasPrefix("phone:") ?? false }

    /// + on a suggestion: it joins the list that was shuffled (liked songs or the playlist).
    func keepSuggestion(_ item: MediaItem) {
        guard let list = smartShuffleList else { return }
        upNext.keepSuggestion(item)
        syncUpNext()
        if list.id == LocalLibrary.likedListId {
            if !library.isLiked(item.videoId) { library.toggleLike(item) }
            library.notify("Added to Liked songs")
        } else if let uuid = UUID(uuidString: String(list.id.dropFirst("phone:".count))) {
            library.add(item, toPlaylist: uuid)
            library.notify("Added to \(list.name)")
        }
    }

    /// Reads the followed artists' pages (at most 15, one at a time) for releases from about the
    /// last four months of last year on; kept for six hours unless the follows change.
    func loadReleases(force: Bool = false) async {
        let artists = Array(library.library.followed.prefix(15))
        let key = artists.compactMap(\.browseId).joined(separator: ",")
        guard !artists.isEmpty else {
            releases = []
            releasesFor = nil
            return
        }
        if !force, let releasesFor, releasesFor.key == key, Date().timeIntervalSince(releasesFor.at) < 6 * 3600 { return }
        var pages: [ArtistPage] = []
        for artist in artists {
            guard let browseId = artist.browseId else { continue }
            if let page = try? await self.artist(browseId) { pages.append(page) }
        }
        guard !pages.isEmpty else { return }
        let since = Calendar.current.component(.year, from: Date().addingTimeInterval(-120 * 86_400))
        releases = Releases.recent(from: pages, since: since)
        releasesFor = (key, Date())
    }

    // MARK: Spotify import

    /// Finds each song of a Spotify export on YouTube Music (one songs search per song, a short
    /// pause between them), then adds the liked songs and makes each playlist on the phone. Its
    /// listening history becomes months at once; then each month's top songs are looked up so
    /// they can play. Runs on when the import screen closes; a cancel keeps what was matched so far.
    func startImport(_ export: SpotifyExport) {
        importTask?.cancel()
        importProgress = ImportProgress(total: export.trackCount)
        importTask = Task { [weak self] in
            guard let self else { return }
            // Years of plays are grouped off the main thread.
            let listens = export.listens
            let history = await Task.detached(priority: .userInitiated) { SpotifyHistory.months(listens) }.value
            if !history.isEmpty { library.importSpotifyMonths(history) }
            let historyTracks = history.isEmpty ? [] : SpotifyHistory.tracksToMatch(library.library.spotifyMonths)
            importProgress?.total += historyTracks.count
            importProgress?.historyPlays = listens.count
            importProgress?.historyMonths = history.count
            var liked: [MediaItem] = []
            for track in export.liked {
                guard !Task.isCancelled else { break }
                if let found = await find(track) { liked.append(found) }
            }
            importProgress?.likedAdded = library.like(liked, collect: false)
            for list in export.playlists {
                guard !Task.isCancelled else { break }
                var songs: [MediaItem] = []
                for track in list.tracks {
                    guard !Task.isCancelled else { break }
                    if let found = await find(track) { songs.append(found) }
                }
                if !songs.isEmpty {
                    library.createPlaylist(named: list.name, items: songs)
                    importProgress?.playlistsMade += 1
                }
            }
            var matches: [SpotifyTrack: MediaItem] = [:]
            for track in historyTracks {
                guard !Task.isCancelled else { break }
                if let found = await find(track, listMissing: false) { matches[track] = found }
            }
            if !matches.isEmpty { library.applySpotifyMatches(matches) }
            importProgress?.finished = true
        }
    }

    func cancelImport() {
        importTask?.cancel()
        importProgress?.cancelled = true
    }

    func clearImport() {
        guard importProgress?.finished ?? true else { return }
        importProgress = nil
    }

    /// `listMissing`: songs not found go on the screen's Not found list (not for history songs).
    private func find(_ track: SpotifyTrack, listMissing: Bool = true) async -> MediaItem? {
        defer { importProgress?.done += 1 }
        if let known = importMatches[track] {
            importProgress?.matched += 1
            return known
        }
        let results = (try? await loadWithRetry(2) { try await self.search(track.query, filter: .songs) }) ?? []
        try? await Task.sleep(for: .milliseconds(250))
        guard let found = SpotifyExport.match(track, in: results) else {
            guard listMissing else { return nil }
            importProgress?.missed.append(track.artist.isEmpty ? track.title : "\(track.title) — \(track.artist)")
            return nil
        }
        importMatches[track] = found
        importProgress?.matched += 1
        return found
    }
}
