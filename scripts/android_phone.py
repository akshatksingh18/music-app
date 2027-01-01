"""Reads, presses and photographs the screen of the CI emulator for `android-screens.py`."""
import re
import subprocess
import sys
import time
import xml.etree.ElementTree as tree
from pathlib import Path

APP = "com.akshat.encore"
out = Path(sys.argv[1])
out.mkdir(parents=True, exist_ok=True)
problems = []
count = 0


def adb(*words, raw=False):
    done = subprocess.run(["adb", *words], capture_output=True, timeout=60)
    return done.stdout if raw else done.stdout.decode(errors="replace")


def nodes():
    for _ in range(4):
        text = adb("exec-out", "uiautomator", "dump", "/dev/tty")
        start, end = text.find("<?xml"), text.rfind("</hierarchy>")
        if start >= 0 and end > 0:
            screen = tree.fromstring(text[start:end + 12])
            # The hidden YouTube Music page lies under the app's screens; its buttons are not the app's.
            for node in list(screen.iter("node")):
                for page in [child for child in node if child.get("class") == "android.webkit.WebView"]:
                    node.remove(page)
            found = list(screen.iter("node"))
            # The emulator's own "isn't responding" message, never this app's.
            late = next((node.get("text") for node in found if "isn't responding" in node.get("text", "")), "")
            if not late or "Encore" in late:
                return found
            print("Closed:", late)
            left, top, right, bottom = map(int, re.findall(r"\d+", next(n for n in found if n.get("text") == "Wait").get("bounds")))
            adb("shell", "input", "tap", str((left + right) // 2), str((top + bottom) // 2))
        time.sleep(1)
    return []


def find(label, exact=True, last=False):
    matches = []
    for node in nodes():
        for words in (node.get("text"), node.get("content-desc")):
            if words and (words == label if exact else label.lower() in words.lower()):
                left, top, right, bottom = map(int, re.findall(r"\d+", node.get("bounds")))
                matches.append(((left + right) // 2, (top + bottom) // 2))
                break
    return (matches[-1] if last else matches[0]) if matches else None


def wait(label, seconds=20, **how):
    end = time.time() + seconds
    while time.time() < end:
        place = find(label, **how)
        if place:
            return place
        time.sleep(1)
    problems.append(f"'{label}' did not show")
    print("MISSING", label, "| on screen:", " · ".join((node.get("text") or node.get("content-desc"))[:24] for node in nodes() if node.get("text") or node.get("content-desc"))[:700])
    shot("missing-" + re.sub(r"\W+", "-", label.lower()).strip("-"))
    return None


def tap(label, seconds=12, otherwise=None, **how):
    """Presses what has this label, or a known place on the 1080 x 2400 screen when nothing has it."""
    place = wait(label, seconds, **how) or otherwise
    if place:
        adb("shell", "input", "tap", *map(str, place))
        time.sleep(1.5)
    return place


def hold(label, **how):
    """Long-presses what has this label."""
    place = wait(label, 12, **how)
    if place:
        adb("shell", "input", "swipe", *map(str, place * 2), "900")
        time.sleep(1.5)
    return place


def seek(label, times=8, **how):
    """Scrolls down a page until the label shows."""
    for _ in range(times):
        if find(label, **how):
            return True
        adb("shell", "input", "swipe", "500", "1700", "500", "800", "400")
        time.sleep(1)
    return bool(wait(label, 2, **how))


def swiped(label):
    """Presses an option further down a sheet."""
    for _ in range(4):
        if find(label):
            break
        adb("shell", "input", "swipe", "500", "1900", "500", "1000", "300")
        time.sleep(1)
    return tap(label, 2)


def shot(name):
    global count
    count += 1
    (out / f"{count:02}-{name}.png").write_bytes(adb("exec-out", "screencap", "-p", raw=True))


def back():
    adb("shell", "input", "keyevent", "4")
    time.sleep(1.2)


def playing():
    session = adb("shell", "dumpsys", "media_session")
    part = session[session.find(APP):] if APP in session else ""
    return re.search(r"state=PlaybackState \{state=(\w+)[^}]*position=(\d+)", part)
