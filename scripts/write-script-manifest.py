"""Writes manifest.json for the page scripts CI publishes (PageScripts.swift, ScriptManifest).

Usage: write-script-manifest.py <folder> <api> <build> <commit>
"""
import hashlib
import json
import sys
from pathlib import Path


def main() -> None:
    folder, api, build, commit = Path(sys.argv[1]), int(sys.argv[2]), int(sys.argv[3]), sys.argv[4]
    files = {
        path.name: hashlib.sha256(path.read_bytes()).hexdigest()
        for path in sorted(folder.iterdir())
        if path.suffix == ".js" or path.name == "blocklist.json"
    }
    manifest = {"api": api, "build": build, "commit": commit, "files": files}
    (folder / "manifest.json").write_text(json.dumps(manifest, indent=1, sort_keys=True) + "\n", encoding="utf-8")
    print(f"manifest: build {build}, {len(files)} files")


if __name__ == "__main__":
    main()
