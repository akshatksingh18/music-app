#!/usr/bin/env python3
"""Check a built MusicApp.app (or the .ipa holding it) before it is offered for sideloading.

Usage: check-app.py <MusicApp.app | MusicApp.ipa>

Fails unless the bundle has the expected identity, background audio, every page script and the
blocklist, an arm64 binary, no entitlements in its ad-hoc signature, and no provisioning
profile, extensions or Watch app. Runs on macOS: it uses `codesign` and `lipo`.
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
WEB_FILES = ("core.js", "adprune.js", "background.js", "bridge.js", "adskip.js", "blocklist.json")
FORBIDDEN = ("embedded.mobileprovision", "PlugIns", "Watch", "AppClips", "Extensions")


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


def check(app: Path) -> None:
    info = plistlib.loads((app / "Info.plist").read_bytes())
    if info.get("CFBundleIdentifier") != BUNDLE_ID:
        fail(f"bundle ID is {info.get('CFBundleIdentifier')!r}, expected {BUNDLE_ID}")
    if "audio" not in info.get("UIBackgroundModes", []):
        fail("Info.plist lacks UIBackgroundModes audio")
    for name in FORBIDDEN:
        if (app / name).exists():
            fail(f"bundle contains {name}")

    web = app / "Web"
    for name in WEB_FILES:
        if not (web / name).is_file() or (web / name).stat().st_size == 0:
            fail(f"Web/{name} is missing or empty")
    json.loads((web / "blocklist.json").read_text(encoding="utf-8"))

    arches = subprocess.run(["lipo", "-archs", str(app / EXECUTABLE)], capture_output=True, text=True, check=False)
    if arches.returncode != 0 or "arm64" not in arches.stdout.split():
        fail(f"binary architectures: {arches.stdout.strip() or arches.stderr.strip()}")

    signed = subprocess.run(
        ["codesign", "--display", "--entitlements", "-", "--xml", str(app)],
        capture_output=True,
        check=False,
    )
    if signed.returncode != 0:
        fail("the app has no valid ad-hoc signature: " + signed.stderr.decode(errors="replace"))
    entitlements = plistlib.loads(signed.stdout) if signed.stdout.strip() else {}
    if entitlements:
        fail(f"expected no entitlements, found {sorted(entitlements)}")

    print(
        f"check-app: OK {BUNDLE_ID} {info.get('CFBundleShortVersionString')} "
        f"({info.get('CFBundleVersion')}), background audio, {len(WEB_FILES)} web files, no entitlements"
    )


def main() -> None:
    if len(sys.argv) != 2:
        fail(__doc__.strip().splitlines()[2])
    with tempfile.TemporaryDirectory() as scratch:
        check(find_app(Path(sys.argv[1]), Path(scratch)))


if __name__ == "__main__":
    main()
