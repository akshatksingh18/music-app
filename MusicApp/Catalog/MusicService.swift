import Foundation
import MusicCore
import Observation

/// The mixes Siri, Shortcuts and the icon can start, built on the phone from history.
enum MusicMix: String, CaseIterable, Sendable {
    case timeOfDay, onRepeat, rediscover, forgotten, recent, discover, recentlyLiked, yearAgo, newFinds
}

/// The stretch "Play my top songs" covers (Apple Music's Replay, Spotify's top songs).
enum TopSongsPeriod: String, CaseIterable, Sendable {
    case lastMonth, thisMonth, thisYear, allTime
}

/// What the screens use: YouTube Music's catalogue through the page, what to play, and the
/// app's own queue. Requests run in the page with its session; responses are parsed off the
/// main thread by MusicCore's `CatalogParser`.
@MainActor
@Observable
final class MusicService {
    let player: PlayerController
    let library: LibraryStore

    /// Kept between launches, so Queue and Resume carry on where they were left.
    var upNext = MusicService.loadUpNext() ?? UpNext()
    /// The song asked for last, named by the players until the page names it.
    var starting: MediaItem? { didSet { startingAt = Date() } }
    @ObservationIgnored var startingAt = Date.distantPast
    /// The radio's tunings once the app plays the radio itself (`tune`).
    var radioChips: [RadioTuning] = []
    @ObservationIgnored var tuneTask: Task<Void, Never>?
    @ObservationIgnored var refillTask: Task<Void, Never>?
    /// The list or radio the music is playing from, when the app started it.
    var playingFrom: String? { didSet { PlayingFrom(name: playingFrom, list: nil).save() } }
    /// That list itself, for as long as `playingFrom` keeps its name (`playingList`).
    var playingSource: (name: String, list: MediaItem)?
    /// Both as the app was last left, until something plays (`+List`).
    @ObservationIgnored let leftFrom = PlayingFrom.load()
    /// The page's queue for the song playing, shared by the player and Queue.
    var queuePage: QueuePage?
    @ObservationIgnored private var queueRequest = UUID()
    private(set) var queueError: String?
    /// The song playing with its artist and album links, once the page's queue for it loaded.
    private(set) var current: MediaItem?
    var sleepTimer: SleepTimer?
    /// Songs still to finish before the sleep timer pauses (`.songs`), the one playing included.
    var sleepSongsLeft: Int?
    /// The song each phone list was last at, for its page's Continue.
    var listProgress = ListProgress.load()
    /// Progress launch could not read (before the first unlock): never saved over until read.
    @ObservationIgnored var listProgressUnread = ListProgress.saved() == nil
    /// Smart shuffle (beside Shuffle on liked songs and phone playlists): suggestions mixed in.
    var smartShuffle = UserDefaults.standard.bool(forKey: "smartShuffle") {
        didSet { UserDefaults.standard.set(smartShuffle, forKey: "smartShuffle") }
    }
    /// Keep the target of + with the queue, including after Resume.
    var smartShuffleList: (id: String, name: String)? {
        guard let id = upNext.sourceID, let name = upNext.contextName else { return nil }
        return (id, name)
    }
    @ObservationIgnored var radioTask: Task<Void, Never>?
    @ObservationIgnored var smartShuffleTask: Task<Void, Never>?

    enum SleepTimer: Equatable {
        case at(Date)
        /// At the end of this many songs, the one playing counted first (1: the end of this song).
        case songs(Int)
        /// At the end of the phone list playing.
        case endOfList
    }

    /// New albums and singles from followed artists, for Home.
    var releases: [MediaItem] = []
    /// This week's Discover mix and its week (`Mixes.discoverWeek`), for Home.
    /// `seeds` are the songs it grew from; `round` counts New picks this week.
    var discover: (week: String, items: [MediaItem], seeds: [MediaItem], round: Int)?
    /// While Discover is being made (a second New picks waits for the first).
    var discoverBusy = false
    /// While set and in the future, plays are not added to history (six hours after the last song).
    var privateUntil: Date? = UserDefaults.standard.object(forKey: MusicService.privateUntilKey) as? Date
    static let privateUntilKey = "privateUntil"

    var isPrivate: Bool { (privateUntil ?? .distantPast) > Date() }

    /// A Spotify import in progress or just finished.
    var importProgress: ImportProgress?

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
        /// Listening history: plays read and months they fill.
        var historyPlays = 0
        var historyMonths = 0
    }

    @ObservationIgnored var importTask: Task<Void, Never>?
    @ObservationIgnored var importMatches: [SpotifyTrack: MediaItem] = [:]
    /// Counts the lyrics versions picked (`+Lyrics`), so the lyrics showing load again.
    var lyricsPicked = 0
    @ObservationIgnored private var lyricsCache: [String: Lyrics?] = [:]
    @ObservationIgnored var songLyricsCache: [String: SongLyrics] = [:]
    @ObservationIgnored private var relatedCache: [String: [Shelf]] = [:]

    /// What the player shows: LRCLIB's timed lines, or plain text, with where it came from.
    struct SongLyrics: Sendable, Codable, Hashable {
        var synced: SyncedLyrics?
        var plain: String?
        var source: String
        var instrumental = false
        /// Kept with a song whose lyrics are not shown (`LyricsChoices`).
        var hidden: Bool?
    }
    @ObservationIgnored var sleepTask: Task<Void, Never>?
    /// When the page last finished loading; nil while it loads.
    @ObservationIgnored var readySince: Date?
    /// A hidden song Akshat chose to play himself, so it is not skipped this time.
    @ObservationIgnored var playAnyway: String?
    @ObservationIgnored var releasesFor: (key: String, at: Date)?
    /// The app has been on screen since it started (`resumeOnOpening` runs once).
    @ObservationIgnored var openedOnce = false
    /// The phone list playing in its own order (not shuffled): its ID and the name UpNext shows.
    @ObservationIgnored var listInOrder: (id: String, name: String)?
    /// The song started last and whether it has counted as a play: left uncounted for another
    /// song, it was skipped (`trackStarted`).
    @ObservationIgnored var lastStarted: (item: MediaItem, counted: Bool, quiet: Bool)?
    /// Listens sent to ListenBrainz (Settings → Scrobbling).
    let scrobbler = Scrobbler()
    /// Likes, playlists and saved lists kept in step with the account (Settings → account).
    let accountSync = AccountSyncer()

    init(player: PlayerController, library: LibraryStore) {
        self.player = player
        self.library = library
        player.onTrackStarted = { [weak self] item in self?.trackStarted(item) }
        player.onListened = { [weak self] item in self?.listened(item) }
        player.onScrobble = { [weak self] item, startedAt in self?.scrobble(item, startedAt: startedAt) }
        player.onPrevious = { [weak self] in self?.previousInPhoneList() ?? false }
        player.onUpNextStarted = { [weak self] videoId in self?.upNextStarted(videoId) }
        player.onPlay = { [weak self] in self?.playOffered() ?? false }
        player.onRepeatChanged = { [weak self] in self?.repeatChanged() }
        player.onSavedNext = { [weak self] in self?.nextAfterSaved() }
        player.onBackOnline = { [weak self] in
            self?.scrobbler.flush()
            self?.accountSync.kick()
        }
        wireDownloads()
        accountSync.music = self
        accountSync.log = { [weak player] text in player?.record(text) }
        player.onPageReady = { [weak self] in
            self?.readySince = Date()
            self?.syncUpNext()
            self?.accountSync.kick()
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

    /// Home's shelves and mood chips; with a mood, Home filtered to it.
    func home(mood: HomeChip? = nil) async throws -> HomeFeed {
        var body: [String: Any] = ["browseId": "FEmusic_home"]
        if let mood { body["params"] = mood.params }
        return try await fetch("browse", body) { CatalogParser.homeFeed(in: $0) }
    }

    /// The shelves after Home's first ones, a part at a time (YouTube Music's page asks for them as
    /// it scrolls). A part that does not load ends it: Home keeps what it has.
    func restOfHome(after first: HomeFeed, parts: Int = 5, add: ([Shelf]) -> Void) async {
        var token = first.continuation
        for _ in 0..<parts {
            guard let current = token, !Task.isCancelled,
                  let feed = try? await fetch("browse", ["continuation": current], parse: { CatalogParser.homeFeed(in: $0) }),
                  !Task.isCancelled else { return }
            add(feed.shelves)
            token = feed.continuation == current ? nil : feed.continuation
        }
    }

    func moods() async throws -> [MoodGroup] {
        try await fetch("browse", ["browseId": "FEmusic_moods_and_genres"]) { CatalogParser.moodGroups(in: $0) }
    }

    func shelves(for mood: Mood) async throws -> [Shelf] {
        var body: [String: Any] = ["browseId": mood.browseId]
        if let params = mood.params { body["params"] = params }
        return try await fetch("browse", body) { CatalogParser.shelves(in: $0) }
    }

    /// A shelf's "More" page: its shelves (often one grid).
    func shelves(for link: ShelfLink) async throws -> [Shelf] {
        var body: [String: Any] = ["browseId": link.browseId]
        if let params = link.params { body["params"] = params }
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

    /// Playlists saved in the YouTube Music library of the signed-in account, less those the
    /// phone library already shows (saved there, or a phone playlist's synced copy).
    func libraryPlaylists() async throws -> [MediaItem] {
        let items = try await fetch("browse", ["browseId": "FEmusic_liked_playlists"]) { root in
            CatalogParser.items(in: root).filter { $0.kind == .playlist && $0.playlistId != nil && $0.playlistId != "LM" }
        }
        return withoutPhoneCopies(items)
    }

    /// Albums saved in the YouTube Music library of the signed-in account, less those saved on
    /// the phone too.
    func libraryAlbums() async throws -> [MediaItem] {
        let items = try await fetch("browse", ["browseId": "FEmusic_liked_albums"]) { root in
            CatalogParser.items(in: root).filter { $0.kind == .album }
        }
        return withoutPhoneCopies(items)
    }

    private func withoutPhoneCopies(_ items: [MediaItem]) -> [MediaItem] {
        let saved = library.library.saved
        var lists = Set(saved.compactMap { $0.playlistId.map(AccountSync.bare) })
        lists.formUnion(accountSync.mirror.linkedAccountIds)
        let pages = Set(saved.compactMap(\.browseId))
        return items.filter { item in
            if let id = item.playlistId, lists.contains(AccountSync.bare(id)) { return false }
            if let page = item.browseId, pages.contains(page) { return false }
            return true
        }
    }

    /// An album or playlist page.
    func collection(_ browseId: String) async throws -> CollectionPage {
        let page = try await fetch("browse", ["browseId": browseId]) { CatalogParser.collection(in: $0) }
        guard var page else { throw PlayerController.PageError.noAnswer }
        if page.kind == .album {
            // Music videos in place of songs: the album's playlist page names the recordings.
            if page.hasVideoTracks, let list = page.playlistId,
               let songs = try? await fetch("browse", ["browseId": "VL" + list], parse: { CatalogParser.collection(in: $0)?.tracks }) {
                let liked = library.library.liked.compactMap(\.videoId)
                page.takeRecordings(from: songs, keeping: Set(liked + player.downloads.songs.map(\.videoId)))
            }
            page.tracks = downloadTracks(of: page)
            for track in page.tracks { if let id = track.videoId { player.albumCovers[id] = track.thumbnail } }
        }
        return page
    }

    /// The tracks after a long playlist's first ones, and the token for the next ones.
    func moreTracks(_ token: String) async throws -> (tracks: [MediaItem], continuation: String?) {
        try await fetch("browse", ["continuation": token]) { CatalogParser.moreTracks(in: $0) }
    }

    /// Fetches the rest of a page's tracks (up to `limit`), for showing, shuffling and downloading.
    func loadRest(of page: inout CollectionPage, limit: Int = 5_000) async throws {
        while let token = page.continuation, page.tracks.count < limit {
            let (tracks, next) = try await moreTracks(token)
            guard !tracks.isEmpty, next != token else {
                page.continuation = nil
                break
            }
            let listId = page.playlistId
            page.tracks += tracks.map { track in
                var track = track
                if track.playlistId == nil { track.playlistId = listId }
                return track
            }
            page.continuation = next
        }
    }

    /// An album or playlist page with all its tracks.
    func fullCollection(_ browseId: String) async throws -> CollectionPage {
        var page = try await collection(browseId)
        try await loadRest(of: &page)
        return page
    }

    /// An artist page.
    func artist(_ browseId: String) async throws -> ArtistPage {
        let page = try await fetch("browse", ["browseId": browseId]) { CatalogParser.artist(in: $0) }
        guard let page else { throw PlayerController.PageError.noAnswer }
        return page
    }

    /// One song by its video ID.
    func song(_ videoId: String) async throws -> MediaItem? {
        try await fetch("next", ["videoId": videoId, "isAudioOnly": true]) { CatalogParser.queue(in: $0)?.entries.first { $0.item.videoId == videoId }?.item }
    }

    /// What YouTube Music suggests for the text typed so far.
    func suggestions(_ text: String) async throws -> SearchSuggestions {
        try await fetch("music/get_search_suggestions", ["input": text]) { CatalogParser.suggestions(in: $0) }
    }

    /// The song's lyrics from YouTube Music (plain text), or nil when it has none.
    func lyrics(for videoId: String) async throws -> Lyrics? {
        if let cached = lyricsCache[videoId] { return cached }
        let browseId: String?
        if let page = queuePage, page.current?.videoId == videoId, let known = page.lyricsBrowseId {
            browseId = known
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

    /// The player's Related tab for a song (Qobuz's Explore): YouTube Music's shelves of songs
    /// like it, its artist's other songs, playlists and similar artists; empty when it has none.
    func related(for videoId: String) async throws -> [Shelf] {
        if let cached = relatedCache[videoId] { return cached }
        let browseId: String?
        if let page = queuePage, page.current?.videoId == videoId, let known = page.relatedBrowseId {
            browseId = known
        } else {
            browseId = try await fetch("next", ["videoId": videoId, "isAudioOnly": true]) { CatalogParser.relatedBrowseId(in: $0) }
        }
        guard let browseId else { return [] }
        let shelves = try await fetch("browse", ["browseId": browseId]) { CatalogParser.shelves(in: $0) }
        relatedCache[videoId] = shelves
        return shelves
    }

    /// The song's lyrics: LRCLIB's timed lyrics when the setting allows and it has them, else
    /// YouTube Music's text, else LRCLIB's plain text. Nil when neither has any.
    func songLyrics(for item: MediaItem) async throws -> SongLyrics? {
        guard let videoId = item.videoId else { return nil }
        if let chosen = LyricsChoices.all[videoId] { return chosen.hidden == true ? nil : chosen }
        if let cached = songLyricsCache[videoId] { return cached }
        // A downloaded song's lyrics were kept with it, so they show offline too.
        if let data = player.downloads.lyricsData(of: videoId), let kept = try? JSONDecoder().decode(SongLyrics.self, from: data) {
            songLyricsCache[videoId] = kept
            return kept
        }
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

    func loadQueue() async {
        let request = UUID()
        queueRequest = request
        queueError = nil
        if queuePage?.current?.videoId != player.state.videoId {
            // Within one list the page keeps to its first order (`QueuePage.moved`).
            let list = player.state.playlistId
            let moved = queuePage.flatMap { page in
                list != nil && page.playlistId == list ? player.state.videoId.flatMap { page.moved(to: $0) } : nil
            }
            queuePage = moved
            current = moved?.current
        }
        guard player.canStream, let videoId = player.state.videoId else {
            queuePage = nil
            current = nil
            return
        }
        var body: [String: Any] = ["videoId": videoId, "isAudioOnly": true]
        if let list = player.state.playlistId { body["playlistId"] = list }
        do {
            var page = try await fetch("next", body) { CatalogParser.queue(in: $0) }
            for (index, entry) in (page?.entries ?? []).enumerated() {
                if let id = entry.item.videoId, let cover = player.albumCovers[id] { page?.entries[index].item.thumbnail = cover }
            }
            guard request == queueRequest, !Task.isCancelled, player.state.videoId == videoId else { return }
            if let page, let kept = queuePage, kept.playlistId == page.playlistId, kept.current?.videoId == videoId {
                queuePage = kept.refreshed(with: page)
            } else {
                queuePage = page
            }
            queueError = nil
            if let playing = page?.current, playing.videoId == videoId {
                current = playing
                library.enrich(playing)
            } else {
                current = nil
            }
            if player.repeatMode == "all", pageOwnsQueue { repeatChanged() }
        } catch {
            guard request == queueRequest, !Task.isCancelled, player.state.videoId == videoId, queuePage == nil else { return }
            queueError = PlayerController.describe(error)
        }
    }

    func fetch<Value: Sendable>(
        _ endpoint: String, _ body: [String: Any], parse: @escaping @Sendable (Any) -> Value
    ) async throws -> Value {
        let text = try await player.request(endpoint, body: body)
        return try await Task.detached(priority: .userInitiated) {
            parse(try CatalogParser.object(from: Data(text.utf8)))
        }.value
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
