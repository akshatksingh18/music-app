import Foundation

/// Shuffle that spreads each artist's songs through the list, the way people expect a shuffle
/// to sound: every artist's songs get evenly spaced slots with a random offset and jitter, and
/// songs that would still follow one by the same artist are moved apart (`separate`).
public enum SpreadShuffle {
    public static func shuffled<G: RandomNumberGenerator>(_ items: [MediaItem], using generator: inout G) -> [MediaItem] {
        guard items.count > 2 else { return items.shuffled(using: &generator) }
        let groups = Dictionary(grouping: items.shuffled(using: &generator)) { artistKey($0) }
        var placed: [(slot: Double, item: MediaItem)] = []
        for key in groups.keys.sorted() {
            guard let songs = groups[key] else { continue }
            let count = Double(songs.count)
            let offset = Double.random(in: 0..<1, using: &generator) / count
            for (index, song) in songs.enumerated() {
                let jitter = Double.random(in: -0.1...0.1, using: &generator) / count
                placed.append((Double(index) / count + offset + jitter, song))
            }
        }
        var order = placed.sorted { $0.slot < $1.slot }.map { (key: artistKey($0.item), item: $0.item) }
        separate(&order)
        return order.map { $0.item }
    }

    public static func shuffled(_ items: [MediaItem]) -> [MediaItem] {
        var generator = SystemRandomNumberGenerator()
        return shuffled(items, using: &generator)
    }

    /// Songs in a row by the same artist (0 when none).
    public static func neighbours(_ items: [MediaItem]) -> Int {
        let keys = items.map(artistKey)
        return zip(keys, keys.dropFirst()).filter { !$0.0.isEmpty && $0.0 == $0.1 }.count
    }

    /// Two passes over songs that follow one by the same artist: first swap in the next later
    /// song by someone else, then move what is still touching (often at the end) into an
    /// earlier gap between two other artists. When one artist has most of the list, the fewest
    /// possible pairs are left.
    static func separate(_ order: inout [(key: String, item: MediaItem)]) {
        guard order.count > 2 else { return }
        for index in 1..<order.count {
            let before = order[index - 1].key
            guard !before.isEmpty, order[index].key == before else { continue }
            if let swap = order[(index + 1)...].firstIndex(where: { $0.key != before }) {
                order.swapAt(index, swap)
            }
        }
        var index = 1
        while index < order.count {
            let artist = order[index].key
            if !artist.isEmpty, artist == order[index - 1].key, let gap = order.indices.first(where: { gap in
                gap != index && gap != index + 1 && (gap == 0 || order[gap - 1].key != artist) && order[gap].key != artist
            }) {
                let song = order.remove(at: index)
                order.insert(song, at: gap < index ? gap : gap - 1)
            }
            index += 1
        }
    }

    static func artistKey(_ item: MediaItem) -> String {
        LocalLibrary.normalized(LocalLibrary.mainArtist(of: item))
    }
}
