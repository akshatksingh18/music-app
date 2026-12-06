import Foundation
import MusicCore
import Observation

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

    init(player: PlayerController, library: LibraryStore) {
        self.player = player
        self.library = library
        player.onTrackStarted = { [weak library] item in library?.recordPlay(item) }
        player.onUpNextStarted = { [weak self] videoId in self?.upNextStarted(videoId) }
        player.onPageReady = { [weak self] in self?.syncUpNext() }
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

    /// Loads the page's queue for the song playing.
    func loadQueue() async {
        guard let videoId = player.state.videoId else {
            queuePage = nil
            return
        }
        var body: [String: Any] = ["videoId": videoId, "isAudioOnly": true]
        if let list = player.state.playlistId { body["playlistId"] = list }
        do {
            queuePage = try await fetch("next", body) { CatalogParser.queue(in: $0) }
            queueError = nil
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
            player.play(videoId: videoId, playlistId: item.playlistId ?? item.radioPlaylistId)
            playingFrom = context ?? "\(item.title) radio"
        case .album, .playlist:
            guard let list = item.playlistId else { return }
            upNext.endContext()
            player.play(videoId: nil, playlistId: list)
            playingFrom = item.title
        case .artist, .unknown:
            return
        }
        syncUpNext()
    }

    /// Plays a list from the phone (liked songs, history, a playlist, a shelf) from one song on.
    func play(list: [MediaItem], startingAt index: Int, name: String) {
        let tracks = list.filter { $0.videoId != nil }
        guard tracks.indices.contains(index), let videoId = tracks[index].videoId else { return }
        player.play(videoId: videoId, playlistId: nil)
        upNext.startContext(Array(tracks[(index + 1)...].prefix(300)), name: name)
        playingFrom = name
        syncUpNext()
    }

    func shuffle(list: [MediaItem], name: String) {
        play(list: list.filter { $0.videoId != nil }.shuffled(), startingAt: 0, name: name)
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
    func syncUpNext() {
        player.setUpNext(upNext.next)
    }

    private func upNextStarted(_ videoId: String) {
        upNext.started(videoId)
        syncUpNext()
    }
}
