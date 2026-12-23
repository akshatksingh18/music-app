import Foundation

/// A YouTube Music list the app took over (`UpNext.takeOver`): where to ask for more of it.
public struct PageTail: Codable, Equatable, Sendable {
    public var playlistId: String
    /// What a radio is tuned to (`RadioTuning`).
    public var params: String?
    /// The last song of it known so far, in the list's own order.
    public var lastVideoId: String

    public init(playlistId: String, params: String? = nil, lastVideoId: String) {
        self.playlistId = playlistId
        self.params = params
        self.lastVideoId = lastVideoId
    }
}

/// The list playing after the queued songs: taking one over from YouTube Music, shuffling it on
/// and off, and editing it song by song.
extension UpNext {
    // MARK: Lists from YouTube Music

    /// The app steps through YouTube Music's list itself from here on, so it can be shuffled and
    /// edited, and carries on after queued songs. The queued songs stay.
    public mutating func takeOver(before: [MediaItem], current: MediaItem?, after: [MediaItem], name: String,
                                  playlistId: String?, params: String? = nil) {
        startContext(after, name: name, first: current)
        fullContext = before + fullContext
        previous = Array(before.suffix(Self.previousLimit))
        playing = current
        setTail(playlistId, params, last: after.last ?? current)
    }

    /// Other songs after the one playing (a radio tuned another way).
    public mutating func replaceRest(with items: [MediaItem], playlistId: String?, params: String? = nil) {
        guard isPhoneList else { return }
        context = items
        fullContext = previous + (playing.map { [$0] } ?? []) + items
        suggestedIds = nil
        shuffledStore = nil
        orderStore = nil
        loopedStore = nil
        setTail(playlistId, params, last: items.last ?? playing)
    }

    private mutating func setTail(_ playlistId: String?, _ params: String?, last: MediaItem?) {
        guard let playlistId, let last = last?.videoId else { return pageStore = nil }
        pageStore = PageTail(playlistId: playlistId, params: params, lastVideoId: last)
    }

    /// Where more of the list comes from; nil for lists that end.
    public var tail: PageTail? { pageStore }

    /// A YouTube Music radio or mix, which never ends by itself.
    public var isRadio: Bool { pageStore?.playlistId.hasPrefix("RD") ?? false }

    /// Few songs are left of a list that has more.
    public var needsMore: Bool { pageStore != nil && context.count < 5 }

    /// The most songs of one list kept.
    public static let listLimit = 500

    /// More of the list, in its own order; songs already in it are left out. With nothing new the
    /// list ends.
    public mutating func extend(with items: [MediaItem]) {
        guard isPhoneList, let tail = pageStore else { return }
        var seen = Set((fullContext + previous + context + (playing.map { [$0] } ?? [])).compactMap(\.videoId))
        let fresh = items.filter { song in song.videoId.map { seen.insert($0).inserted } ?? false }
        guard !fresh.isEmpty, let last = items.last?.videoId else { return pageStore = nil }
        context += isShuffled ? SpreadShuffle.shuffled(fresh) : fresh
        fullContext = Array((fullContext + fresh).suffix(Self.listLimit))
        if let order = orderStore { orderStore = Array((order + fresh.compactMap(\.videoId)).suffix(Self.listLimit)) }
        pageStore = PageTail(playlistId: tail.playlistId, params: tail.params, lastVideoId: last)
    }

    // MARK: Shuffle and repeat

    public var isShuffled: Bool { isPhoneList && shuffledStore == true }

    /// Shuffles the rest of the list, artists spread apart, keeping its own order for later.
    public mutating func shuffleContext() {
        if shuffledStore != true { orderStore = fullContext.compactMap(\.videoId) }
        context = SpreadShuffle.shuffled(context)
        shuffledStore = true
    }

    /// Shuffle off: the list carries on in its own order from the song playing (as Spotify). A
    /// list saved before its order was kept stays in the order it has.
    public mutating func unshuffleContext() {
        guard shuffledStore == true else { return }
        shuffledStore = nil
        guard let order = orderStore else { return }
        orderStore = nil
        var songs: [String: MediaItem] = [:]
        for song in context + fullContext { if let id = song.videoId, songs[id] == nil { songs[id] = song } }
        // Songs swiped to the top wait there already.
        let waiting = Set(queued.compactMap(\.videoId))
        if let id = playing?.videoId, let place = order.firstIndex(of: id) {
            context = order[(place + 1)...].filter { !waiting.contains($0) }.compactMap { songs[$0] }
        } else {
            let left = Set(context.compactMap(\.videoId))
            context = order.filter(left.contains).compactMap { songs[$0] }
        }
        fullContext = order.compactMap { songs[$0] }
    }

    /// Repeat all turned off again before the refilled list started: it ends after this song.
    public mutating func unloop() {
        guard loopedStore == true else { return }
        loopedStore = nil
        context = []
    }

    // MARK: Editing

    /// Takes one song out of what plays next; it stays out when the list repeats or its own order
    /// comes back.
    @discardableResult
    public mutating func removeContext(at index: Int, expecting id: String) -> Bool {
        guard context.indices.contains(index), context[index].id == id else { return false }
        let item = context.remove(at: index)
        if let place = fullContext.lastIndex(where: { $0.videoId == item.videoId }) { fullContext.remove(at: place) }
        if let place = orderStore?.lastIndex(where: { $0 == item.videoId }) { orderStore?.remove(at: place) }
        return true
    }

    /// Undo for one change to the list: as it was when the same song still plays, else the song
    /// taken out (`item`) comes next.
    public mutating func undo(to before: UpNext, item: MediaItem) {
        if playing?.videoId == before.playing?.videoId, contextName == before.contextName {
            self = before
        } else if isPhoneList, !context.contains(where: { $0.id == item.id }) {
            context.insert(item, at: 0)
        }
    }

    /// A drag: the new order is the list's own unless it is shuffled.
    public mutating func moveContext(from source: IndexSet, to destination: Int) {
        let moved = Self.moved(context, from: source, to: destination)
        guard moved != context else { return }
        context = moved
        guard !isShuffled else { return }
        let ahead = Set(moved.compactMap(\.videoId))
        fullContext = fullContext.filter { !ahead.contains($0.videoId ?? "") } + moved
    }

    /// Moves one song of the list to the front of the queued songs, so it plays next.
    @discardableResult
    public mutating func queueFromContext(at index: Int, expecting id: String) -> Bool {
        guard context.indices.contains(index), context[index].id == id else { return false }
        queued.insert(context.remove(at: index), at: 0)
        return true
    }
}
