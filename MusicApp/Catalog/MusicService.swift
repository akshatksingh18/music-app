import Foundation
import MusicCore
import Observation

/// The mixes Siri, Shortcuts and the icon can start, built on the phone from history.
enum MusicMix: String, CaseIterable, Sendable {
    case timeOfDay, onRepeat, rediscover, recent
}

/// What the screens use: YouTube Music's catalogue through the page, what to play, and the
/// app's own queue. Requests run in the page with its session; responses are parsed off the
/// main thread by MusicCore's `CatalogParser`.
@MainActor
@Observable
final class MusicService {
    let player: PlayerController
    let library: LibraryStore

    private(set) var upNext = UpNext()
    /// The list or radio the music is playing from, when the app started it.
    private(set) var playingFrom: String?
    /// The page's queue for the song playing, loaded by the Queue screen.
    private(set) var queuePage: QueuePage?
    private(set) var queueError: String?
    /// The song playing with its artist and album links, once the page's queue for it loaded.
    private(set) var current: MediaItem?
    private(set) var sleepTimer: SleepTimer?

    enum SleepTimer: Equatable {
        case at(Date)
        case endOfSong
    }

    /// New albums and singles from followed artists, for Home.
    private(set) var releases: [MediaItem] = []
    /// While set and in the future, plays are not added to history (six hours after the last song).
    private(set) var privateUntil: Date? = UserDefaults.standard.object(forKey: "privateUntil") as? Date

    var isPrivate: Bool { (privateUntil ?? .distantPast) > Date() }

    /// A Spotify import in progress or just finished.
    private(set) var importProgress: ImportProgress?

    struct ImportProgress: Equatable {
        var total: Int
        var done = 0
        var matched = 0
        /// "Title — Artist" of songs YouTube Music did not have, in order.
        var missed: [String] = []
        var finished = false
        var cancelled = false
        var playlistsMade = 0
        var likedAdded = 0
    }

    @ObservationIgnored private var importTask: Task<Void, Never>?
    @ObservationIgnored private var importMatches: [SpotifyTrack: MediaItem] = [:]
    @ObservationIgnored private var lyricsCache: [String: Lyrics?] = [:]
    @ObservationIgnored private var songLyricsCache: [String: SongLyrics] = [:]

    /// What the player shows: LRCLIB's timed lines, or plain text, with where it came from.
    struct SongLyrics: Sendable {
        var synced: SyncedLyrics?
        var plain: String?
        var source: String
        var instrumental = false
    }
    @ObservationIgnored private var sleepTask: Task<Void, Never>?
    /// When the page last finished loading; nil while it loads.
    @ObservationIgnored private var readySince: Date?
    /// A hidden song Akshat chose to play himself, so it is not skipped this time.
    @ObservationIgnored private var playAnyway: String?
    @ObservationIgnored private var releasesFor: (key: String, at: Date)?
    @ObservationIgnored private let savedResumePoint = ResumePoint.load()

    init(player: PlayerController, library: LibraryStore) {
        self.player = player
        self.library = library
        player.onTrackStarted = { [weak self] item in self?.trackStarted(item) }
        player.onListened = { [weak self] item in self?.listened(item) }
        player.onPrevious = { [weak self] in self?.previousInPhoneList() ?? false }
        player.onUpNextStarted = { [weak self] videoId in self?.upNextStarted(videoId) }
        player.onPageReady = { [weak self] in
            self?.readySince = Date()
            self?.syncUpNext()
        }
    }

    /// Waits until the page has loaded and had a moment to start its player, for actions that
    /// arrive at launch (Siri, Shortcuts, the icon's quick actions). False after the timeout.
    func waitUntilReady(timeout: Duration = .seconds(25)) async -> Bool {
        let clock = ContinuousClock()
        let deadline = clock.now + timeout
        while clock.now < deadline {
            if !player.isLoading, let since = readySince, Date().timeIntervalSince(since) >= 1.5 { return true }
            try? await Task.sleep(for: .milliseconds(250))
        }
        return false
    }

    // MARK: Catalogue

    func home() async throws -> [Shelf] {
        try await fetch("browse", ["browseId": "FEmusic_home"]) { CatalogParser.shelves(in: $0) }
    }

    func moods() async throws -> [MoodGroup] {
        try await fetch("browse", ["browseId": "FEmusic_moods_and_genres"]) { CatalogParser.moodGroups(in: $0) }
    }

    func shelves(for mood: Mood) async throws -> [Shelf] {
        var body: [String: Any] = ["browseId": mood.browseId]
        if let params = mood.params { body["params"] = params }
        return try await fetch("browse", body) { CatalogParser.shelves(in: $0) }
    }

    func search(_ query: String) async throws -> SearchResults {
        try await fetch("search", ["query": query]) { CatalogParser.searchResults(in: $0) }
    }

    func search(_ query: String, filter: SearchFilter) async throws -> [MediaItem] {
        var body: [String: Any] = ["query": query]
        if let params = filter.params { body["params"] = params }
        return try await fetch("search", body) { root in
            CatalogParser.shelves(in: root).first?.items ?? CatalogParser.items(in: root)
        }
    }

    /// Playlists saved in the YouTube Music library of the signed-in account.
    func libraryPlaylists() async throws -> [MediaItem] {
        try await fetch("browse", ["browseId": "FEmusic_liked_playlists"]) { root in
            CatalogParser.items(in: root).filter { $0.kind == .playlist && $0.playlistId != nil && $0.playlistId != "LM" }
        }
    }

    /// Albums saved in the YouTube Music library of the signed-in account.
    func libraryAlbums() async throws -> [MediaItem] {
        try await fetch("browse", ["browseId": "FEmusic_liked_albums"]) { root in
            CatalogParser.items(in: root).filter { $0.kind == .album }
        }
    }

    /// An album or playlist page.
    func collection(_ browseId: String) async throws -> CollectionPage {
        let page = try await fetch("browse", ["browseId": browseId]) { CatalogParser.collection(in: $0) }
        guard let page else { throw PlayerController.PageError.noAnswer }
        return page
    }

    /// An artist page.
    func artist(_ browseId: String) async throws -> ArtistPage {
        let page = try await fetch("browse", ["browseId": browseId]) { CatalogParser.artist(in: $0) }
        guard let page else { throw PlayerController.PageError.noAnswer }
        return page
    }

    /// What YouTube Music suggests for the text typed so far.
    func suggestions(_ text: String) async throws -> SearchSuggestions {
        try await fetch("music/get_search_suggestions", ["input": text]) { CatalogParser.suggestions(in: $0) }
    }

    /// The song's lyrics from YouTube Music (plain text), or nil when it has none.
    func lyrics(for videoId: String) async throws -> Lyrics? {
        if let cached = lyricsCache[videoId] { return cached }
        let browseId: String?
        if let page = queuePage, page.current?.videoId == videoId {
            browseId = page.lyricsBrowseId
        } else {
            browseId = try await fetch("next", ["videoId": videoId, "isAudioOnly": true]) { CatalogParser.lyricsBrowseId(in: $0) }
        }
        guard let browseId else {
            lyricsCache[videoId] = .some(nil)
            return nil
        }
        let lyrics = try await fetch("browse", ["browseId": browseId]) { CatalogParser.lyrics(in: $0) }
        lyricsCache[videoId] = .some(lyrics)
        return lyrics
    }

    /// The song's lyrics: LRCLIB's timed lyrics when the setting allows and it has them, else
    /// YouTube Music's text, else LRCLIB's plain text. Nil when neither has any.
    func songLyrics(for item: MediaItem) async throws -> SongLyrics? {
        guard let videoId = item.videoId else { return nil }
        if let cached = songLyricsCache[videoId] { return cached }
        var record: LRCLIBRecord?
        if LRCLIBClient.isEnabled { record = try? await LRCLIBClient.record(for: item) }
        var result: SongLyrics?
        if let record, record.hasSynced, let synced = SyncedLyrics(lrc: record.syncedLyrics ?? "") {
            result = SongLyrics(synced: synced, source: "Source: LRCLIB")
        } else if record?.instrumental == true {
            result = SongLyrics(source: "Source: LRCLIB", instrumental: true)
        } else {
            do {
                if let words = try await lyrics(for: videoId) { result = SongLyrics(plain: words.text, source: words.source) }
            } catch {
                guard let record, record.hasPlain else { throw error }
            }
            if result == nil, let record, record.hasPlain {
                result = SongLyrics(plain: record.plainLyrics, source: "Source: LRCLIB")
            }
        }
        if let result { songLyricsCache[videoId] = result }
        return result
    }

    /// Loads the page's queue for the song playing, and with it the song's artist and album links.
    func loadQueue() async {
        guard let videoId = player.state.videoId else {
            queuePage = nil
            current = nil
            return
        }
        var body: [String: Any] = ["videoId": videoId, "isAudioOnly": true]
        if let list = player.state.playlistId { body["playlistId"] = list }
        do {
            let page = try await fetch("next", body) { CatalogParser.queue(in: $0) }
            guard player.state.videoId == videoId else { return }
            queuePage = page
            queueError = nil
            if let playing = page?.current, playing.videoId == videoId {
                current = playing
                library.enrich(playing)
            } else {
                current = nil
            }
        } catch {
            queueError = PlayerController.describe(error)
        }
    }

    private func fetch<Value: Sendable>(
        _ endpoint: String, _ body: [String: Any], parse: @escaping @Sendable (Any) -> Value
    ) async throws -> Value {
        let text = try await player.request(endpoint, body: body)
        return try await Task.detached(priority: .userInitiated) {
            parse(try CatalogParser.object(from: Data(text.utf8)))
        }.value
    }

    // MARK: Playing

    /// Plays an item: a song with its radio, an album or playlist from its start.
    func play(_ item: MediaItem, from context: String? = nil) {
        switch item.kind {
        case .song, .video:
            guard let videoId = item.videoId else { return }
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
    func play(list: [MediaItem], startingAt index: Int, name: String, source: MediaItem? = nil) {
        let tracks = list.filter { $0.videoId != nil }
        guard tracks.indices.contains(index), let videoId = tracks[index].videoId else { return }
        playAnyway = videoId
        player.play(videoId: videoId, playlistId: nil)
        upNext.startContext(Array(library.library.playable(Array(tracks[(index + 1)...])).prefix(300)), name: name, first: tracks[index])
        if let source { library.noteList(source) }
        playingFrom = name
        syncUpNext()
    }

    func shuffle(list: [MediaItem], name: String, source: MediaItem? = nil) {
        play(list: library.library.playable(list.filter { $0.videoId != nil }).shuffled(), startingAt: 0, name: name, source: source)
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
        guard let page = try? await collection(browseId), !page.tracks.isEmpty else { return false }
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

    // MARK: Discovery

    /// Songs to add to a phone playlist: YouTube Music's radios for up to three of its songs,
    /// taken in turn, without songs already in it or hidden.
    func playlistSuggestions(for playlist: LocalPlaylist) async throws -> [MediaItem] {
        var radios: [[MediaItem]] = []
        var lastError: Error?
        for seed in PlaylistSuggestions.seeds(playlist.items) {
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
        let exclude = Set(playlist.items.compactMap(\.videoId) + library.library.hidden.compactMap(\.videoId))
        return PlaylistSuggestions.pick(from: radios, excluding: exclude)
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
            upNext.endContext()
            playAnyway = videoId
            let nearEnd = point.item.duration.map { point.position > $0 - 8 } ?? false
            player.play(videoId: videoId, playlistId: point.playlistId ?? point.item.radioPlaylistId, startAt: nearEnd ? 0 : point.position)
            playingFrom = "Where you left off"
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

    // MARK: Spotify import

    /// Finds each song of a Spotify export on YouTube Music (one songs search per song, a short
    /// pause between them), then adds the liked songs and makes each playlist on the phone. Runs
    /// on when the import screen closes; a cancel keeps what was matched so far.
    func startImport(_ export: SpotifyExport) {
        importTask?.cancel()
        importProgress = ImportProgress(total: export.trackCount)
        importTask = Task { [weak self] in
            guard let self else { return }
            var liked: [MediaItem] = []
            for track in export.liked {
                guard !Task.isCancelled else { break }
                if let found = await find(track) { liked.append(found) }
            }
            importProgress?.likedAdded = library.like(liked)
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

    private func find(_ track: SpotifyTrack) async -> MediaItem? {
        defer { importProgress?.done += 1 }
        if let known = importMatches[track] {
            importProgress?.matched += 1
            return known
        }
        let results = (try? await loadWithRetry(2) { try await self.search(track.query, filter: .songs) }) ?? []
        try? await Task.sleep(for: .milliseconds(250))
        guard let found = SpotifyExport.match(track, in: results) else {
            importProgress?.missed.append(track.artist.isEmpty ? track.title : "\(track.title) — \(track.artist)")
            return nil
        }
        importMatches[track] = found
        importProgress?.matched += 1
        return found
    }

    // MARK: Sleep timer

    /// Pauses at a time or at the end of the song playing; nil turns the timer off.
    func setSleepTimer(_ timer: SleepTimer?) {
        sleepTask?.cancel()
        sleepTimer = timer
        guard let timer else { return }
        let startedOn = player.state.trackKey
        sleepTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                guard let self, !Task.isCancelled else { return }
                let now = Date()
                let state = player.state
                let due: Bool
                switch timer {
                case .at(let date):
                    due = now >= date
                case .endOfSong:
                    // Just before the end, or right after the next song started if that was missed.
                    let nearEnd = state.duration > 0 && !state.adShowing && player.position(at: now) >= state.duration - 1.2
                    due = nearEnd || (!state.title.isEmpty && state.trackKey != startedOn)
                }
                if due {
                    if state.isPlaying { player.control(.pause) }
                    sleepTimer = nil
                    return
                }
            }
        }
    }

    func startRadio(_ item: MediaItem) {
        guard let radio = item.radioPlaylistId else { return }
        var seed = item
        seed.playlistId = radio
        play(seed, from: "\(item.title) radio")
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
    private func trackStarted(_ item: MediaItem) {
        if let videoId = item.videoId, library.isHidden(videoId), videoId != playAnyway {
            player.record("Skipped a hidden song")
            player.control(.next)
            return
        }
        upNext.nowPlaying(item)
        if isPrivate { setPrivate(true) }
        loopPhoneListIfRepeating()
    }

    /// The song played long enough to count: into history, unless private or hidden.
    private func listened(_ item: MediaItem) {
        guard !isPrivate, !library.isHidden(item.videoId) else { return }
        library.recordPlay(item)
    }

    /// Previous in a phone list: back to the start after three seconds in, else the song before.
    /// Elsewhere the page's own Previous runs (false).
    private func previousInPhoneList() -> Bool {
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
        player.play(videoId: videoId, playlistId: nil)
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
    }

    private func upNextStarted(_ videoId: String) {
        upNext.started(videoId)
        loopPhoneListIfRepeating()
        syncUpNext()
    }
}

extension MediaItem {
    /// Liked songs as one list, for Home's Jump back in.
    static func likedList(_ count: Int) -> MediaItem {
        MediaItem(kind: .playlist, title: "Liked songs", subtitle: "\(count) songs", browseId: LocalLibrary.likedListId)
    }

    /// A phone playlist as one list, for Home's Jump back in.
    static func phoneList(_ playlist: LocalPlaylist) -> MediaItem {
        MediaItem(kind: .playlist, title: playlist.name, subtitle: "Your playlist",
                  thumbnail: playlist.items.first?.thumbnail, browseId: LocalLibrary.phoneListId(playlist.id))
    }

    /// The phone playlist an entry of Jump back in stands for, if it is one.
    var phonePlaylistId: UUID? {
        guard let browseId, browseId.hasPrefix("phone:"), browseId != LocalLibrary.likedListId else { return nil }
        return UUID(uuidString: String(browseId.dropFirst("phone:".count)))
    }
}

extension CollectionPage {
    /// The album or playlist as one item, for saving and Jump back in.
    func listItem(browseId: String) -> MediaItem {
        MediaItem(kind: kind == .album ? .album : .playlist, title: title, subtitle: artist.isEmpty ? subtitle : artist,
                  artist: artist, thumbnail: thumbnail, playlistId: playlistId, browseId: browseId)
    }
}
