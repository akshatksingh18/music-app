import CryptoKit
import Foundation
import MusicCore

/// The page scripts and request rules: the app's own (`Web/`), or a newer tested set CI publishes
/// on Akshat's GitHub (`web-scripts` branch), fetched in front at most every six hours, kept in
/// Application Support only when every file matches its SHA-256, and used from the next launch.
/// Only files the app already has can be replaced, only for its script format
/// (`Web/scripts-api.txt`), and the app's own win once it is as new.
@MainActor
enum PageScripts {
    static let source = URL(string: "https://raw.githubusercontent.com/akshatksingh18/music-app/web-scripts/")!
    private static let checkedKey = "pageScriptsChecked"
    private static let checkEvery: TimeInterval = 6 * 3600

    private static var folder: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("PageScripts", isDirectory: true)
    }

    private static var manifestURL: URL { folder.appendingPathComponent("manifest.json") }

    static let api: Int = {
        guard let url = Bundle.main.url(forResource: "scripts-api", withExtension: "txt", subdirectory: "Web"),
              let text = try? String(contentsOf: url, encoding: .utf8) else { return 0 }
        return Int(text.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0
    }()

    static let appBuild = Int(Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "") ?? 0

    /// The app's own files (`bridge.js`, `blocklist.json`) and their SHA-256.
    private static let bundled: [String: Data] = {
        guard let web = Bundle.main.url(forResource: "Web", withExtension: nil),
              let names = try? FileManager.default.contentsOfDirectory(atPath: web.path) else { return [:] }
        var files: [String: Data] = [:]
        for name in names where name.hasSuffix(".js") || name == "blocklist.json" {
            files[name] = try? Data(contentsOf: web.appendingPathComponent(name))
        }
        return files
    }()

    private static let bundledHashes = bundled.mapValues(hash)

    /// The update in use since launch (read once, so a newer one kept meanwhile waits).
    static let inUse: (manifest: ScriptManifest, files: [String: String])? = readKept()

    /// A page file's text: the update's when one is in use and has it, else the app's own.
    static func text(_ name: String) -> String? {
        if let kept = inUse?.files[name] { return kept }
        return bundled[name].flatMap { String(data: $0, encoding: .utf8) }
    }

    static var summary: String {
        if let inUse { return "Updated to build \(inUse.manifest.build) (\(inUse.manifest.commit.prefix(7)))" }
        return "The app's own (build \(appBuild))"
    }

    private static func hash(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    private static func readKept() -> (manifest: ScriptManifest, files: [String: String])? {
        guard TestSettings.load().updatePageScripts,
              let data = try? Data(contentsOf: manifestURL),
              let manifest = try? JSONDecoder().decode(ScriptManifest.self, from: data) else { return nil }
        // An app installed since is as new: its own files win, so the kept ones go.
        if manifest.build <= appBuild {
            try? FileManager.default.removeItem(at: folder)
            return nil
        }
        var stored: [String: String] = [:]
        var texts: [String: String] = [:]
        for (name, wanted) in manifest.files where bundledHashes[name] != wanted {
            guard let file = try? Data(contentsOf: folder.appendingPathComponent(name)) else { continue }
            stored[name] = hash(file)
            texts[name] = String(data: file, encoding: .utf8)
        }
        guard ScriptUpdates.usable(manifest, api: api, build: appBuild, stored: stored, bundled: bundledHashes) else {
            return nil
        }
        return (manifest, texts)
    }

    /// The update kept on the phone, whether or not it runs yet.
    private static func keptManifest() -> ScriptManifest? {
        (try? Data(contentsOf: manifestURL)).flatMap { try? JSONDecoder().decode(ScriptManifest.self, from: $0) }
    }

    /// Settings turned updates off: the kept files go (the app's own run from the next launch).
    static func removeKept() {
        try? FileManager.default.removeItem(at: folder)
        UserDefaults.standard.removeObject(forKey: checkedKey)
    }

    /// Fetches a newer tested set if there is one. Returns a line for the log when something
    /// happened; nil when it was not time, nothing was newer, or the phone is offline.
    static func checkForUpdate(now: Date = Date()) async -> String? {
        let defaults = UserDefaults.standard
        if let last = defaults.object(forKey: checkedKey) as? Date, now.timeIntervalSince(last) < checkEvery { return nil }
        let session = URLSession(configuration: .ephemeral)
        defer { session.finishTasksAndInvalidate() }
        guard let data = try? await fetch(source.appendingPathComponent("manifest.json"), with: session) else { return nil }
        defaults.set(now, forKey: checkedKey)
        guard let remote = try? JSONDecoder().decode(ScriptManifest.self, from: data) else {
            return "Page scripts: the published list could not be read"
        }
        guard let names = ScriptUpdates.filesToFetch(remote, api: api, build: appBuild, kept: keptManifest(),
                                                     bundled: bundledHashes) else { return nil }
        let staging = FileManager.default.temporaryDirectory.appendingPathComponent("PageScripts-\(UUID().uuidString)")
        do {
            try FileManager.default.createDirectory(at: staging, withIntermediateDirectories: true)
            for name in names {
                let file = try await fetch(source.appendingPathComponent(name), with: session)
                guard hash(file) == remote.files[name] else {
                    try? FileManager.default.removeItem(at: staging)
                    return "Page scripts: \(name) from build \(remote.build) did not match its hash; not used"
                }
                try file.write(to: staging.appendingPathComponent(name), options: .atomic)
            }
            try data.write(to: staging.appendingPathComponent("manifest.json"), options: .atomic)
            try FileManager.default.createDirectory(at: folder.deletingLastPathComponent(), withIntermediateDirectories: true)
            if FileManager.default.fileExists(atPath: folder.path) {
                _ = try FileManager.default.replaceItemAt(folder, withItemAt: staging)
            } else {
                try FileManager.default.moveItem(at: staging, to: folder)
            }
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            var kept = folder
            try? kept.setResourceValues(values)
        } catch {
            try? FileManager.default.removeItem(at: staging)
            return "Page scripts: build \(remote.build) not kept (\(error.localizedDescription))"
        }
        return "Page scripts: build \(remote.build) kept (\(names.count) changed); used from the next launch"
    }

    private static func fetch(_ url: URL, with session: URLSession) async throws -> Data {
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20)
        request.httpShouldHandleCookies = false
        let (data, response) = try await session.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200, data.count <= ScriptUpdates.mostBytes else {
            throw URLError(.badServerResponse)
        }
        return data
    }
}
