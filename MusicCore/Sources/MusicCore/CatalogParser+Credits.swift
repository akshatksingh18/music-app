import Foundation

/// Who made a song: "Performed by", "Written by" and the names under it.
public struct SongCredit: Hashable, Sendable, Identifiable {
    public var role: String
    public var names: [String]

    public var id: String { role }

    public init(role: String, names: [String]) {
        self.role = role
        self.names = names
    }
}

extension CatalogParser {
    /// The page of a song's credits.
    public static func creditsBrowseId(of videoId: String) -> String { "MPTC" + videoId }

    /// The credits in that page's answer; empty when YouTube Music has none (music videos).
    public static func credits(in root: Any) -> [SongCredit] {
        guard let dialog = first("dismissableDialogRenderer", in: root) else { return [] }
        return (array(dialog["sections"]) ?? []).compactMap { section in
            guard let content = dict(dict(section)?["dismissableDialogContentSectionRenderer"]) else { return nil }
            let role = text(content["title"])
            // One name a line.
            let names = text(content["subtitle"]).components(separatedBy: .newlines)
                .map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
            return role.isEmpty || names.isEmpty ? nil : SongCredit(role: role, names: names)
        }
    }
}
