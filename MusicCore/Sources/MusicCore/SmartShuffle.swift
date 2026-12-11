import Foundation

/// Smart shuffle, as Spotify has it: while a phone list plays shuffled, songs suggested from its
/// own songs' radios are mixed in, one after every few of the list's songs. They are marked in
/// the queue, where + keeps one in the list.
public enum SmartShuffle {
    /// List songs between two suggestions.
    public static let every = 3
    /// The most suggestions mixed into one shuffle.
    public static let limit = 30

    /// The list with suggestions mixed in (none already in the list, none twice), and the ones
    /// used. Stops when the suggestions run out; never ends the list on a suggestion.
    public static func interleave(_ list: [MediaItem], suggestions: [MediaItem], every: Int = every,
                                  limit: Int = limit) -> (mixed: [MediaItem], added: [MediaItem]) {
        guard every > 0 else { return (list, []) }
        var seen = Set(list.compactMap(\.videoId))
        var pool = suggestions.filter { song in song.videoId.map { seen.insert($0).inserted } ?? false }.makeIterator()
        var mixed: [MediaItem] = []
        var added: [MediaItem] = []
        for (index, song) in list.enumerated() {
            mixed.append(song)
            let isLast = index == list.count - 1
            guard (index + 1) % every == 0, !isLast, added.count < limit, let suggestion = pool.next() else { continue }
            mixed.append(suggestion)
            added.append(suggestion)
        }
        return (mixed, added)
    }
}

extension UpNext {
    /// Mixes suggestions into the rest of the phone list playing (smart shuffle); returns how
    /// many went in. Repeat all starts the list again without them.
    @discardableResult
    public mutating func mixIn(_ suggestions: [MediaItem]) -> Int {
        guard isPhoneList else { return 0 }
        let result = SmartShuffle.interleave(context, suggestions: suggestions)
        replaceContext(result.mixed)
        suggestedIds = (suggestedIds ?? []).union(result.added.compactMap(\.videoId))
        return result.added.count
    }

    /// Whether smart shuffle put this song in the list.
    public func isSuggested(_ item: MediaItem) -> Bool {
        item.videoId.map { suggestedIds?.contains($0) ?? false } ?? false
    }

    /// Takes the mark off a suggestion kept in the list.
    public mutating func keepSuggestion(_ item: MediaItem) {
        guard let id = item.videoId else { return }
        suggestedIds?.remove(id)
    }
}
