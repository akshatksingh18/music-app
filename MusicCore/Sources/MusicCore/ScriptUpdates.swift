import Foundation

/// What CI publishes on the `web-scripts` branch once a build's checks and build pass: the page
/// scripts' format (`api`, from `Web/scripts-api.txt`), the build they came from, and each file's
/// SHA-256. The app takes them only for its own format and only when newer than itself.
public struct ScriptManifest: Codable, Equatable, Sendable {
    public var api: Int
    public var build: Int
    public var commit: String
    /// File name (`bridge.js`, `blocklist.json`) to its SHA-256, 64 lowercase hex characters.
    public var files: [String: String]

    public init(api: Int, build: Int, commit: String, files: [String: String]) {
        self.api = api
        self.build = build
        self.commit = commit
        self.files = files
    }
}

/// Page-script updates without a reinstall: which files to fetch, and whether those kept may run.
public enum ScriptUpdates {
    /// No one file is larger (they are a few KB each).
    public static let mostBytes = 500_000

    public static func isHash(_ text: String) -> Bool {
        text.count == 64 && text.allSatisfy { ("0"..."9").contains($0) || ("a"..."f").contains($0) }
    }

    /// The files to fetch from `remote`, or nil when it is not for this app: another format, not
    /// newer than the app or the update kept, a file the app does not have or one missing, or a
    /// malformed hash. Files the same as the app's own are not fetched.
    public static func filesToFetch(_ remote: ScriptManifest, api: Int, build: Int,
                                    kept: ScriptManifest?, bundled: [String: String]) -> [String]? {
        guard remote.api == api, remote.build > max(build, kept?.build ?? 0),
              Set(remote.files.keys) == Set(bundled.keys),
              remote.files.values.allSatisfy(isHash) else { return nil }
        return remote.files.filter { bundled[$0.key] != $0.value }.keys.sorted()
    }

    /// Whether a kept update may run at launch: same format, newer than the app, and every file
    /// that differs from the app's own kept and matching its hash (`stored`: name to SHA-256).
    public static func usable(_ manifest: ScriptManifest, api: Int, build: Int,
                              stored: [String: String], bundled: [String: String]) -> Bool {
        guard manifest.api == api, manifest.build > build,
              Set(manifest.files.keys) == Set(bundled.keys) else { return false }
        return manifest.files.allSatisfy { name, hash in bundled[name] == hash || stored[name] == hash }
    }
}
