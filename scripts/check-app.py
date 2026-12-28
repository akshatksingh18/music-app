#!/usr/bin/env python3
"""Check a built MusicApp.app (or the .ipa holding it) before it is offered for sideloading.

Usage: check-app.py <MusicApp.app | MusicApp.ipa> [--controls]

Fails unless the bundle has the expected identity, background audio, every page script and the
blocklist, an arm64 binary, no entitlements in its ad-hoc signature, and no provisioning
profile or Watch app. Without --controls it must hold no extensions; with it, exactly the
Control Center controls extension, matching the app's version, also without entitlements.
Runs on macOS: it uses `codesign` and `lipo`.
"""
import json
import plistlib
import subprocess
import sys
import tempfile
import zipfile
from pathlib import Path

BUNDLE_ID = "com.akshat.personal.musicapp"
EXECUTABLE = "MusicApp"
WEB_FILES = ("core.js", "adprune.js", "background.js", "api.js", "bridge.js", "adskip.js", "offline.js", "download.js", "wholefile.js", "sabrlib.js", "sabrtest.js", "datasaver.js", "skips.js", "speed.js", "blocklist.json")
FORBIDDEN = ("embedded.mobileprovision", "Watch", "AppClips", "Extensions")
CONTROLS = "MusicControls.appex"
CONTROLS_ID = BUNDLE_ID + ".controls"


def fail(message: str) -> None:
    print(f"check-app: FAIL: {message}")
    sys.exit(1)


def find_app(path: Path, scratch: Path) -> Path:
    if path.suffix == ".app":
        return path
    if path.suffix != ".ipa":
        fail(f"expected a .app or .ipa, got {path.name}")
    with zipfile.ZipFile(path) as archive:
        names = archive.namelist()
        if not all(name.startswith("Payload/") for name in names):
            fail("the IPA holds files outside Payload/")
        archive.extractall(scratch)
    apps = list((scratch / "Payload").glob("*.app"))
    if len(apps) != 1:
        fail(f"expected one app in Payload/, found {len(apps)}")
    return apps[0]


def entitlements_of(bundle: Path) -> dict:
    signed = subprocess.run(
        ["codesign", "--display", "--entitlements", "-", "--xml", str(bundle)],
        capture_output=True,
        check=False,
    )
    if signed.returncode != 0:
        fail(f"{bundle.name} has no valid ad-hoc signature: " + signed.stderr.decode(errors="replace"))
    return plistlib.loads(signed.stdout) if signed.stdout.strip() else {}


def check_controls(app: Path, info: dict) -> None:
    plugins = app / "PlugIns"
    found = sorted(p.name for p in plugins.iterdir()) if plugins.is_dir() else []
    if found != [CONTROLS]:
        fail(f"expected PlugIns/{CONTROLS} only, found {found}")
    appex = plugins / CONTROLS
    ext = plistlib.loads((appex / "Info.plist").read_bytes())
    if ext.get("CFBundleIdentifier") != CONTROLS_ID:
        fail(f"controls bundle ID is {ext.get('CFBundleIdentifier')!r}, expected {CONTROLS_ID}")
    point = ext.get("NSExtension", {}).get("NSExtensionPointIdentifier")
    if point != "com.apple.widgetkit-extension":
        fail(f"controls extension point is {point!r}")
    for key in ("CFBundleShortVersionString", "CFBundleVersion"):
        if ext.get(key) != info.get(key):
            fail(f"controls {key} {ext.get(key)!r} differs from the app's {info.get(key)!r}")
    if entitlements_of(appex):
        fail("the controls extension has entitlements")


def check(app: Path, controls: bool) -> None:
    info = plistlib.loads((app / "Info.plist").read_bytes())
    if info.get("CFBundleIdentifier") != BUNDLE_ID:
        fail(f"bundle ID is {info.get('CFBundleIdentifier')!r}, expected {BUNDLE_ID}")
    if info.get("CFBundleIcons", {}).get("CFBundlePrimaryIcon", {}).get("CFBundleIconName") != "AppIcon" or not (app / "Assets.car").is_file():
        fail("the app icon is missing")
    if "audio" not in info.get("UIBackgroundModes", []):
        fail("Info.plist lacks UIBackgroundModes audio")
    for name in FORBIDDEN:
        if (app / name).exists():
            fail(f"bundle contains {name}")
    if controls:
        check_controls(app, info)
    elif (app / "PlugIns").exists():
        fail("bundle contains PlugIns")

    web = app / "Web"
    for name in WEB_FILES:
        if not (web / name).is_file() or (web / name).stat().st_size == 0:
            fail(f"Web/{name} is missing or empty")
    json.loads((web / "blocklist.json").read_text(encoding="utf-8"))

    arches = subprocess.run(["lipo", "-archs", str(app / EXECUTABLE)], capture_output=True, text=True, check=False)
    if arches.returncode != 0 or "arm64" not in arches.stdout.split():
        fail(f"binary architectures: {arches.stdout.strip() or arches.stderr.strip()}")

    entitlements = entitlements_of(app)
    if entitlements:
        fail(f"expected no entitlements, found {sorted(entitlements)}")

    print(
        f"check-app: OK {BUNDLE_ID} {info.get('CFBundleShortVersionString')} "
        f"({info.get('CFBundleVersion')}), background audio, {len(WEB_FILES)} web files, no entitlements, "
        f"{'controls extension' if controls else 'no extensions'}"
    )


def main() -> None:
    args = sys.argv[1:]
    controls = "--controls" in args
    paths = [a for a in args if a != "--controls"]
    if len(paths) != 1:
        fail(__doc__.strip().splitlines()[2])
    with tempfile.TemporaryDirectory() as scratch:
        check(find_app(Path(paths[0]), Path(scratch)), controls)


if __name__ == "__main__":
    main()
