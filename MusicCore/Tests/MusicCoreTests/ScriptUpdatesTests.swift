import MusicCore
import XCTest

/// Page scripts updated from Akshat's GitHub run only when they are for this app and intact.
final class ScriptUpdatesTests: XCTestCase {
    private let old = String(repeating: "a", count: 64)
    private let new = String(repeating: "b", count: 64)
    private let same = String(repeating: "c", count: 64)

    private var bundled: [String: String] { ["bridge.js": old, "core.js": same] }

    private func manifest(api: Int = 1, build: Int = 172, bridge: String? = nil) -> ScriptManifest {
        ScriptManifest(api: api, build: build, commit: "abc", files: ["bridge.js": bridge ?? new, "core.js": same])
    }

    func testOnlyChangedFilesOfANewerBuildForThisFormatAreFetched() {
        XCTAssertEqual(ScriptUpdates.filesToFetch(manifest(), api: 1, build: 171, kept: nil, bundled: bundled), ["bridge.js"])
        XCTAssertNil(ScriptUpdates.filesToFetch(manifest(api: 2), api: 1, build: 171, kept: nil, bundled: bundled), "another format")
        XCTAssertNil(ScriptUpdates.filesToFetch(manifest(build: 171), api: 1, build: 171, kept: nil, bundled: bundled), "not newer than the app")
        XCTAssertNil(ScriptUpdates.filesToFetch(manifest(), api: 1, build: 171, kept: manifest(), bundled: bundled), "already kept")
        XCTAssertEqual(ScriptUpdates.filesToFetch(manifest(bridge: old), api: 1, build: 171, kept: nil, bundled: bundled), [], "nothing changed")
    }

    func testAManifestWithStrangeFilesOrHashesIsRefused() {
        var extra = manifest()
        extra.files["evil.js"] = new
        XCTAssertNil(ScriptUpdates.filesToFetch(extra, api: 1, build: 171, kept: nil, bundled: bundled), "a file the app does not have")
        var missing = manifest()
        missing.files["core.js"] = nil
        XCTAssertNil(ScriptUpdates.filesToFetch(missing, api: 1, build: 171, kept: nil, bundled: bundled), "a file missing")
        XCTAssertNil(ScriptUpdates.filesToFetch(manifest(bridge: "XYZ"), api: 1, build: 171, kept: nil, bundled: bundled))
        XCTAssertFalse(ScriptUpdates.isHash(String(repeating: "A", count: 64)), "lowercase only")
    }

    func testAKeptUpdateRunsOnlyWhileNewerThanTheAppAndIntact() {
        XCTAssertTrue(ScriptUpdates.usable(manifest(), api: 1, build: 171, stored: ["bridge.js": new], bundled: bundled))
        XCTAssertFalse(ScriptUpdates.usable(manifest(), api: 1, build: 171, stored: ["bridge.js": old], bundled: bundled), "a changed file")
        XCTAssertFalse(ScriptUpdates.usable(manifest(), api: 1, build: 171, stored: [:], bundled: bundled), "a file missing")
        XCTAssertFalse(ScriptUpdates.usable(manifest(), api: 1, build: 172, stored: ["bridge.js": new], bundled: bundled), "the app caught up")
        XCTAssertFalse(ScriptUpdates.usable(manifest(), api: 2, build: 171, stored: ["bridge.js": new], bundled: bundled), "the app changed format")
    }
}
