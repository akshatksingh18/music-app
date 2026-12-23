import Foundation

/// What plays after the current song, ahead of the page's own queue: songs Akshat queued,
/// then the rest of a list from the phone (liked songs, a local playlist) that is playing.
public struct UpNext: Codable, Equatable, Sendable {
    /// "Play next" and "Add to queue", in order.
    public internal(set) var queued: [MediaItem] = []
    /// The rest of the phone list playing, and its name.
    public internal(set) var context: [MediaItem] = []
    public internal(set) var contextName: String?
    /// Keep the list's identity through queue jumps and Resume, including private playlists.
    public internal(set) var sourceID: String?
    public internal(set) var usesSavedFiles = false
    /// The whole phone list as it started (for Repeat all), in play order.
    public internal(set) var fullContext: [MediaItem] = []
    /// Songs played before the current one while a phone list plays, oldest first (for Previous).
    public internal(set) var previous: [MediaItem] = []
    /// The song playing, as last reported.
    public internal(set) var playing: MediaItem?
    /// Songs smart shuffle mixed into the phone list (optional, so queues saved before it read).
    var suggestedIds: Set<String>?
    /// The other queue (Musicolet's multiple queues, two of them): queued songs set aside until
    /// Switch brings them back (optional, so queues saved before it read).
    var asideStore: [MediaItem]?
    /// The phone list plays shuffled, so Repeat all shuffles it again (optional, so queues saved
    /// before it read).
    var shuffledStore: Bool?

    /// The list's own order (video IDs) while it plays shuffled, for Shuffle off.
    var orderStore: [String]?
    /// YouTube Music's list this one was taken over from, while it has more songs (`PageTail`).
    var pageStore: PageTail?
    /// Repeat all has refilled the list and none of it has played yet.
    var loopedStore: Bool?

    /// The songs waiting in the other queue.
    public var aside: [MediaItem] { asideStore ?? [] }

    /// Swaps the queued songs with the other queue's: sets this queue aside, brings that one
    /// back, or both. Running it again undoes it.
    public mutating func switchQueues() {
        let current = queued
        queued = aside
        asideStore = current.isEmpty ? nil : current
    }

    public static let previousLimit = 50

    public init() {}

    private enum CodingKeys: String, CodingKey {
        case queued, context, contextName, sourceID, usesSavedFiles, fullContext, previous, playing, suggestedIds, asideStore, shuffledStore
        case orderStore, pageStore, loopedStore
    }

    /// Read entry by entry, each field with a default: a damaged song drops alone and the
    /// rest of the queue survives a relaunch.
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        queued = container.lossyArray(of: MediaItem.self, forKey: .queued)
        context = container.lossyArray(of: MediaItem.self, forKey: .context)
        contextName = try? container.decodeIfPresent(String.self, forKey: .contextName)
        sourceID = try? container.decode(String.self, forKey: .sourceID)
        usesSavedFiles = (try? container.decode(Bool.self, forKey: .usesSavedFiles)) ?? (contextName == "Downloads")
        fullContext = container.lossyArray(of: MediaItem.self, forKey: .fullContext)
        previous = container.lossyArray(of: MediaItem.self, forKey: .previous)
        playing = try? container.decodeIfPresent(MediaItem.self, forKey: .playing)
        suggestedIds = try? container.decodeIfPresent(Set<String>.self, forKey: .suggestedIds)
        let aside = container.lossyArray(of: MediaItem.self, forKey: .asideStore)
        asideStore = aside.isEmpty ? nil : aside
        shuffledStore = try? container.decodeIfPresent(Bool.self, forKey: .shuffledStore)
        orderStore = try? container.decodeIfPresent([String].self, forKey: .orderStore)
        pageStore = try? container.decodeIfPresent(PageTail.self, forKey: .pageStore)
        loopedStore = try? container.decodeIfPresent(Bool.self, forKey: .loopedStore)
    }

    /// Whether a list from the phone is playing (the app, not the page, steps through it).
    public var isPhoneList: Bool { contextName != nil }

    /// The song to play instead of the page's next one, if any.
    public var next: MediaItem? { queued.first ?? context.first }

    /// The next few songs the app knows of (queued, then the phone list's), in play order.
    public func upcoming(_ count: Int) -> [MediaItem] {
        Array((queued + context.prefix(max(count, 0))).prefix(max(count, 0)))
    }

    public mutating func playNext(_ item: MediaItem) { queued.insert(item, at: 0) }
    public mutating func add(_ item: MediaItem) { queued.append(item) }

    /// The most songs queued at once (a long playlist added to the queue stops there).
    public static let queueLimit = 500

    /// A whole album or playlist after the song playing, in its order. Returns how many went in.
    @discardableResult
    public mutating func playNext(_ items: [MediaItem]) -> Int {
        let songs = Array(items.filter { $0.videoId != nil }.prefix(max(Self.queueLimit - queued.count, 0)))
        queued.insert(contentsOf: songs, at: 0)
        return songs.count
    }

    /// A whole album or playlist at the end of the queue. Returns how many went in.
    @discardableResult
    public mutating func add(_ items: [MediaItem]) -> Int {
        let songs = Array(items.filter { $0.videoId != nil }.prefix(max(Self.queueLimit - queued.count, 0)))
        queued += songs
        return songs.count
    }

    public mutating func removeQueued(at offsets: IndexSet) {
        queued = queued.enumerated().filter { !offsets.contains($0.offset) }.map(\.element)
    }

    public mutating func takeQueued(at index: Int, expecting id: String) -> MediaItem? {
        guard queued.indices.contains(index), queued[index].id == id else { return nil }
        return queued.remove(at: index)
    }

    public mutating func moveQueued(from source: IndexSet, to destination: Int) {
        queued = Self.moved(queued, from: source, to: destination)
    }

    /// The songs with some moved to another place, as a list's drag reports it; unchanged when
    /// the places are not in it.
    static func moved(_ items: [MediaItem], from source: IndexSet, to destination: Int) -> [MediaItem] {
        guard source.allSatisfy(items.indices.contains), (0...items.count).contains(destination) else { return items }
        let moving = source.sorted().map { items[$0] }
        var rest = items.enumerated().filter { !source.contains($0.offset) }.map(\.element)
        let before = source.filter { $0 < destination }.count
        rest.insert(contentsOf: moving, at: min(max(destination - before, 0), rest.count))
        return rest
    }

    public mutating func clearQueued() { queued = [] }

    /// Undo for clearing or thinning the queue: the earlier queued songs back in their order,
    /// then any queued since that were not among them.
    public mutating func restoreQueued(_ earlier: [MediaItem]) {
        let earlierIds = Set(earlier.map(\.id))
        queued = Array((earlier + queued.filter { !earlierIds.contains($0.id) }).prefix(Self.queueLimit))
    }

    /// Moves the queued songs at these places to the front, keeping their order (Play next on
    /// songs picked in the queue).
    public mutating func moveQueuedToFront(_ offsets: IndexSet) {
        let picked = offsets.sorted().filter { $0 < queued.count }.map { queued[$0] }
        queued = picked + queued.enumerated().filter { !offsets.contains($0.offset) }.map(\.element)
    }

    /// Takes every queued song whose main artist is this one out of the queue; returns how many.
    @discardableResult
    public mutating func removeQueued(byArtist artist: String) -> Int {
        let before = queued.count
        queued.removeAll { LocalLibrary.mainArtist(of: $0).caseInsensitiveCompare(artist) == .orderedSame }
        return before - queued.count
    }

    /// Puts the queued songs in a random order (the phone list after them stays as it is).
    public mutating func shuffleQueued<G: RandomNumberGenerator>(using generator: inout G) {
        queued.shuffle(using: &generator)
    }

    /// Orders for the whole queue at once (Pocket Casts' Up Next sort).
    public enum QueueOrder: String, CaseIterable, Sendable {
        case title = "Title", artist = "Artist", albums = "Albums together", shortest = "Shortest first",
             longest = "Longest first", reversed = "Reverse"
    }

    /// Puts the queued songs in an order; ties keep their places, songs of unknown length go last.
    public mutating func sortQueued(_ order: QueueOrder) {
        let indexed = Array(queued.enumerated())
        // Each key in turn, ignoring case; full ties keep their places.
        func byText(_ keys: [(MediaItem) -> String]) -> [MediaItem] {
            indexed.sorted { first, second in
                for key in keys {
                    let compared = key(first.element).localizedCaseInsensitiveCompare(key(second.element))
                    if compared != .orderedSame { return compared == .orderedAscending }
                }
                return first.offset < second.offset
            }.map { $0.element }
        }
        func byLength(longest: Bool) -> [MediaItem] {
            indexed.sorted {
                switch ($0.element.duration, $1.element.duration) {
                case let (a?, b?) where a != b: return longest ? a > b : a < b
                case (nil, _?): return false
                case (_?, nil): return true
                default: return $0.offset < $1.offset
                }
            }.map { $0.element }
        }
        switch order {
        case .title: queued = byText([{ $0.title }])
        case .artist: queued = byText([{ $0.artist }, { $0.title }])
        case .shortest: queued = byLength(longest: false)
        case .longest: queued = byLength(longest: true)
        case .albums: queued = albumsTogether(queued)
        case .reversed: queued.reverse()
        }
    }

    /// Starts a phone list: the songs after the one starting now play next. A shuffled list
    /// brings its own order (`order`), for Shuffle off.
    public mutating func startContext(_ items: [MediaItem], name: String, first: MediaItem? = nil,
                                      sourceID: String? = nil, usesSavedFiles: Bool = false, shuffled: Bool = false,
                                      order: [MediaItem] = []) {
        suggestedIds = nil
        pageStore = nil
        loopedStore = nil
        orderStore = shuffled && !order.isEmpty ? order.compactMap(\.videoId) : nil
        shuffledStore = shuffled ? true : nil
        self.sourceID = sourceID
        self.usesSavedFiles = usesSavedFiles
        context = items
        contextName = name
        fullContext = (first.map { [$0] } ?? []) + items
        previous = []
        playing = nil
    }

    /// Jump without rebuilding the list. Previous, Repeat all and smart suggestions survive.
    public mutating func jump(to index: Int, expecting id: String) -> MediaItem? {
        guard context.indices.contains(index), context[index].id == id else { return nil }
        let item = context[index]
        context.removeFirst(index + 1)
        loopedStore = nil
        return item
    }

    /// A page list (album, playlist, radio) took over: the phone list stops.
    public mutating func endContext() {
        sourceID = nil
        usesSavedFiles = false
        suggestedIds = nil
        shuffledStore = nil
        orderStore = nil
        pageStore = nil
        loopedStore = nil
        context = []
        contextName = nil
        fullContext = []
        previous = []
    }

    /// A song started: the one before it goes on the Previous stack.
    public mutating func nowPlaying(_ item: MediaItem) {
        guard item.videoId != playing?.videoId else { return }
        if let playing, isPhoneList {
            previous.append(playing)
            if previous.count > Self.previousLimit { previous.removeFirst(previous.count - Self.previousLimit) }
        }
        playing = item
    }

    /// Previous in a phone list: the song before, with the current one put back at the front of
    /// the list so Next returns to it. Nil when there is nothing before.
    public mutating func stepBack() -> MediaItem? {
        guard isPhoneList, let before = previous.popLast() else { return nil }
        if let playing { context.insert(playing, at: 0) }
        playing = nil
        return before
    }

    /// The rest of the phone list, rearranged (smart shuffle's suggestions mixed in).
    mutating func replaceContext(_ items: [MediaItem]) { context = items }

    /// Repeat all: when the phone list has run out, it starts again from its first song, or in a
    /// new order when it plays shuffled (never with `last`, the song now playing, first).
    /// Returns whether it refilled.
    @discardableResult
    public mutating func loopIfFinished(last: String? = nil) -> Bool {
        guard isPhoneList, context.isEmpty, !fullContext.isEmpty, pageStore == nil || isRadio else { return false }
        context = shuffledStore == true ? SpreadShuffle.shuffled(fullContext) : fullContext
        if shuffledStore == true, context.count > 1, let last, context[0].videoId == last { context.append(context.removeFirst()) }
        loopedStore = true
        return true
    }

    /// After a relaunch, Resume brings back the saved phone list and queue when the song it
    /// resumes is the one that was playing. Returns whether it did.
    @discardableResult
    public mutating func restore(_ saved: UpNext, resuming videoId: String) -> Bool {
        guard saved.playing?.videoId == videoId else { return false }
        self = saved
        return true
    }

    /// The page started `videoId` in place of its own next song: drops it from the front.
    public mutating func started(_ videoId: String) {
        if queued.first?.videoId == videoId {
            queued.removeFirst()
        } else if context.first?.videoId == videoId {
            context.removeFirst()
            loopedStore = nil
        }
    }
}
