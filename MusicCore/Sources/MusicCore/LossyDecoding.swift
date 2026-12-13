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
        return list.lossyElements(of: Element.self) { noteDropped(forKey: key) }
    }

    private func noteDropped(forKey key: Key) {
        guard let decoder = try? superDecoder(forKey: key),
              let dropped = decoder.userInfo[.droppedEntries] as? DroppedEntries else { return }
        dropped.count += 1
    }
}

extension UnkeyedDecodingContainer {
    /// The entries that read, in order; `dropped` is called for each one that does not.
    mutating func lossyElements<Element: Decodable>(of type: Element.Type, dropped: () -> Void) -> [Element] {
        var items: [Element] = []
        while !isAtEnd {
            if let item = try? decode(Element.self) {
                items.append(item)
            } else {
                dropped()
                // A failed read does not move past the entry; a null needs `decodeNil` to.
                if (try? decodeNil()) == true { continue }
                if (try? decode(SkippedEntry.self)) == nil { break }
            }
        }
        return items
    }
}

/// A list saved on its own (the download queue), read entry by entry; not a list: empty.
public struct LossyList<Element: Decodable>: Decodable {
    public var items: [Element]

    public init(from decoder: Decoder) throws {
        guard var list = try? decoder.unkeyedContainer() else {
            items = []
            return
        }
        items = list.lossyElements(of: Element.self) {}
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
