import Foundation

extension KeyedDecodingContainer {
    /// An array read entry by entry: a damaged entry is dropped and the rest kept; a missing or
    /// unreadable array is empty. The library file uses it so one bad play or song never costs
    /// the whole file (`LibraryFile`).
    func lossyArray<Element: Decodable>(of type: Element.Type, forKey key: Key) -> [Element] {
        guard contains(key), (try? decodeNil(forKey: key)) != true else { return [] }
        guard var list = try? nestedUnkeyedContainer(forKey: key) else {
            noteDropped(forKey: key)
            return []
        }
        var items: [Element] = []
        while !list.isAtEnd {
            if let item = try? list.decode(Element.self) {
                items.append(item)
            } else {
                noteDropped(forKey: key)
                // A failed read does not move past the entry; a null needs `decodeNil` to.
                if (try? list.decodeNil()) == true { continue }
                if (try? list.decode(SkippedEntry.self)) == nil { break }
            }
        }
        return items
    }

    private func noteDropped(forKey key: Key) {
        guard let decoder = try? superDecoder(forKey: key),
              let dropped = decoder.userInfo[.droppedEntries] as? DroppedEntries else { return }
        dropped.count += 1
    }
}

/// Counts the entries `lossyArray` dropped while one file was read (set as the decoder's
/// `userInfo[.droppedEntries]`), so the file can be kept before anything saves over it.
public final class DroppedEntries: @unchecked Sendable {
    public var count = 0
    public init() {}
}

extension CodingUserInfoKey {
    public static let droppedEntries = CodingUserInfoKey(rawValue: "droppedEntries")!
}

/// Reads any value without looking at it, to step past a damaged entry.
private struct SkippedEntry: Decodable {
    init(from decoder: Decoder) throws {}
}
