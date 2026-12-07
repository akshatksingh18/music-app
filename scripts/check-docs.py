#!/usr/bin/env python3
"""Keep the docs current-state and the source files a readable size. Runs in CI on Linux.

Usage: check-docs.py [repo root, default: the folder above this script]

Fails when a standard doc (CLAUDE.md, features.md, architecture.md, setup.md, todo.md) holds
history: version-by-version sections, CI run IDs, "fixed in build N" notes, or dates in
CLAUDE.md, features.md and architecture.md. setup.md's paragraph starting "Current:" is its one
build line and may name the build. Warns (GitHub annotation, no failure) when a Swift or
JavaScript source file passes SOURCE_LINES lines: split it by subject. The same history patterns
are the workspace's budget hook (.claude/tools/inventory.py), so any agent's edit is caught here.
"""
import re
import sys
from pathlib import Path

DOCS = ("CLAUDE.md", "features.md", "architecture.md", "setup.md", "todo.md")
DATED_DOCS = {"CLAUDE.md", "features.md", "architecture.md"}
SOURCE_DIRS = ("MusicApp", "MusicCore/Sources", "Shared", "MusicControls", "Web")
SOURCE_LINES = 500
MONTHS = "January|February|March|April|May|June|July|August|September|October|November|December"
HISTORY = [
    (re.compile(r"^#{1,6}\s.*\bv?\d+\.\d+(\.\d+)?\b.*\b(additions?|changes|release|round|build)\b", re.I),
     "version-by-version heading"),
    (re.compile(r"^#{1,6}\s+v?\d+\.\d+\.\d+\b"), "version-by-version heading"),
    (re.compile(r"\brun\s+`?\d{8,}`?", re.I), "CI run ID"),
    (re.compile(r"\b(fixed|added|introduced|shipped|crashed|broke|failed)\s+in\s+build\s+\d+", re.I),
     "build history"),
    (re.compile(r"\bbuilds?\s+\d+\s+(crashed|broke|failed|fixed|was never|were never)", re.I), "build history"),
]
DATED = re.compile(rf"\b(on|since|as of)\s+(\d{{1,2}}\s+({MONTHS})|({MONTHS})\s+\d{{1,2}})\b|\b20\d\d-\d\d-\d\d\b")
FENCE = re.compile(r"^\s*(```|~~~)")


def history_flags(name, text):
    flags, fenced, in_current = [], False, False
    for number, line in enumerate(text.splitlines(), 1):
        if FENCE.match(line):
            fenced = not fenced
        if fenced:
            continue
        if name == "setup.md":
            in_current = line.startswith("Current:") or (in_current and line.strip() != "")
            if in_current:
                continue
        reason = next((why for rx, why in HISTORY if rx.search(line)), None)
        if reason is None and name in DATED_DOCS and DATED.search(line):
            reason = "date in a current-state doc"
        if reason:
            flags.append((number, reason, line.strip()[:100]))
    return flags


def main():
    root = Path(sys.argv[1]) if len(sys.argv) > 1 else Path(__file__).resolve().parents[1]
    failures = 0
    for name in DOCS:
        path = root / name
        if not path.is_file():
            continue
        for number, reason, line in history_flags(name, path.read_text(encoding="utf-8")):
            failures += 1
            print(f"::error file={name},line={number}::{reason}: {line}")
    for folder in SOURCE_DIRS:
        for path in sorted((root / folder).rglob("*")):
            if path.suffix not in (".swift", ".js"):
                continue
            lines = sum(1 for _ in path.open(encoding="utf-8"))
            if lines > SOURCE_LINES:
                rel = path.relative_to(root).as_posix()
                print(f"::warning file={rel}::{lines} lines (over {SOURCE_LINES}): split it by subject when next changed")
    print(f"check-docs: {'FAIL' if failures else 'OK'}, {failures} history line(s) in the docs")
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
