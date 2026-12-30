"""Opens the Android app's pages in the CI emulator: `python3 scripts/android-screens.py OUT`.
Keeps a picture of each and fails when the app crashes, a page does not open or YouTube Music's
catalogue does not load. Signed out; a song that a runner's address may not play is only reported."""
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


def swiped(label):
    """Presses an option further down a sheet."""
    adb("shell", "input", "swipe", "500", "2000", "500", "900", "300")
    time.sleep(1.5)
    return tap(label)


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


adb("shell", "settings", "put", "global", "hide_error_dialogs", "1")
adb("logcat", "-c")
adb("shell", "am", "start", "-W", "-n", f"{APP}/.MainActivity")
home = wait("Sign in to YouTube Music", 90)
time.sleep(12)
shot("home")
if not home:
    print("\n".join(node.get("text") for node in nodes() if node.get("text")))
    sys.exit("Home did not open")
adb("shell", "input", "swipe", "500", "1600", "500", "500", "400")
time.sleep(3)
shot("home-further")
tap("Search", last=True)
time.sleep(15)
shot("search")
tap("What do you want to listen to?", otherwise=(540, 330))
adb("shell", "input", "text", "daft%spunk%sget%slucky")
time.sleep(4)
shot("suggestions")
adb("shell", "input", "keyevent", "66")
wait("Top result", 30)
time.sleep(3)
shot("results")
tap("Songs", exact=True)
time.sleep(5)
shot("songs")
tap("Get Lucky (feat", exact=False)
time.sleep(20)
shot("mini-player")
state = playing()
print("Playing:", state.groups() if state else "no media session")
print("\n".join(line for line in adb("logcat", "-d", "-s", "Encore").splitlines() if "Not started" in line))
tap("Get Lucky", exact=False, last=True, otherwise=(400, 2120))
time.sleep(5)
shot("player")
adb("shell", "input", "swipe", "500", "1900", "500", "700", "400")
time.sleep(3)
shot("player-cards")
adb("shell", "input", "swipe", "500", "700", "500", "2000", "300")
time.sleep(1)
if tap("Open queue"):
    time.sleep(4)
    shot("queue")
    back()
if tap("More", last=True):
    shot("options")
    if swiped("Go to artist"):
        time.sleep(8)
        shot("artist")
    else:
        back()
if find("Close"):
    tap("Close")
# Behind the home screen and with the display off, the position has to keep moving.
adb("shell", "input", "keyevent", "3")
time.sleep(3)
shot("phone-home")
adb("shell", "cmd", "statusbar", "expand-notifications")
time.sleep(2)
shot("notification")
adb("shell", "cmd", "statusbar", "collapse")
adb("shell", "input", "keyevent", "223")
first = playing()
time.sleep(45)
second = playing()
refused = "not a bot" in adb("logcat", "-d", "-s", "Encore")
print("YouTube refused this runner's address; playing was not tested" if refused else "", "Background:", first and first.groups(), "->", second and second.groups())
adb("shell", "input", "keyevent", "224")
adb("shell", "wm", "dismiss-keyguard")
adb("shell", "am", "start", "-W", "-n", f"{APP}/.MainActivity")
time.sleep(3)
tap("Your Library")
time.sleep(2)
shot("library")
tap("Liked songs", exact=False)
shot("liked")
back()
tap("Create")
shot("create")
if tap("New playlist"):
    adb("shell", "input", "text", "Night%sdrive")
    tap("Save")
    time.sleep(2)
    shot("playlist")
tap("Home")
tap("Home")
if tap("Menu", otherwise=(83, 190)):
    shot("drawer")
    if tap("Settings"):
        shot("settings")
        back()
if tap("Menu", otherwise=(83, 190)) and tap("Your stats"):
    shot("stats")
log = adb("logcat", "-d")
(out / "log.txt").write_text("\n".join(line for line in log.splitlines() if re.search(r"Encore|AndroidRuntime|chromium|cr_", line))[-200000:], encoding="utf-8")
if "FATAL EXCEPTION" in log and APP in log[log.find("FATAL EXCEPTION"):][:2000]:
    problems.append("The app crashed")
    print(log[log.find("FATAL EXCEPTION"):][:3000])
print("\n".join(problems) or "Every page opened")
sys.exit(bool(problems))
