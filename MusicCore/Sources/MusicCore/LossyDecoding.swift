import Foundation

extension KeyedDecodingContainer {
    /// An array read entry by entry: a damaged entry is dropped and the rest kept; a missing or
    /// unreadable array is empty. The library file uses it so one bad play or song never costs
    /// the whole file (`LibraryFile`).
    func lossyArray<Element: Decodable>(of type: Element.Type, forKey key: Key) -> [Element] {
        guard contains(key), var list = try? nestedUnkeyedContainer(forKey: key) else { return [] }
        var items: [Element] = []
        while !list.isAtEnd {
            if let item = try? list.decode(Element.self) {
                items.append(item)
            } else if (try? list.decode(SkippedEntry.self)) == nil {
                break
            }
        }
        return items
    }
}

/// Reads any value without looking at it, to step past a damaged entry.
private struct SkippedEntry: Decodable {
    init(from decoder: Decoder) throws {}
}
