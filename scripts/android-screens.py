"""Opens the Android app's pages in the CI emulator: `python3 scripts/android-screens.py OUT new|library`.
`new` is a new app, `library` one with a made-up library whose downloads are plain tones, so playing, the
queue and offline use are tested without YouTube. Keeps a picture of each and fails when the app crashes, a page does not open or YouTube Music's
catalogue does not load. Signed out; a song that a runner's address may not play is only reported."""
import io
import json
import math
import re
import struct
import subprocess
import sys
import time
import wave
import xml.etree.ElementTree as tree
from datetime import datetime, timedelta, timezone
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


def as_new():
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


def song(number):
    artists = ["Mira Vale", "Noor & the Tides", "Paper Lanterns", "Otto Fjord", "Lina Marsh"]
    titles = ["Slow Harbour", "Glass Rivers", "Northern Lamps", "Copper Sky", "Paper Boats", "Quiet Engine", "Amber Hours", "Salt and Cedar", "Low Tide", "Winter Radio"]
    who = artists[number * number % 5]
    return {"kind": "song", "title": titles[number % 10] + (f" {number // 10 + 1}" if number >= 10 else ""), "subtitle": who, "artist": who, "album": f"{who.split()[0]} Sessions",
            "videoId": f"demo{number:07}", "duration": 40.0 if number < 4 else 180.0 + number, "artistId": f"UCdemo{number * number % 5}", "albumId": f"MPREdemo{number % 5}"}


def stamp(**ago):
    return (datetime.now(timezone.utc) - timedelta(**ago)).strftime("%Y-%m-%dT%H:%M:%SZ")


def library():
    """A year of listening, playlists and every kind of kept thing, all made up."""
    songs = [song(number) for number in range(30)]
    history = [{"item": songs[(step * step + step // 7) % (30 if step % 3 else 6)], "at": stamp(hours=step * 9 + step % 5), "from": "Evening walk" if step % 2 else "Liked songs"} for step in range(230)]
    months = []
    for back in range(3, 15):
        day = (datetime.now(timezone.utc).replace(day=15) - timedelta(days=30.4 * back))
        top = [{"item": songs[(back + place) % 30], "plays": 24 - place * 2} for place in range(8)]
        months.append({"month": day.strftime("%Y-%m"), "plays": 160 + back * 9, "seconds": 30000.0 + back * 2500, "songs": top, "artists": [{"name": "Mira Vale", "plays": 60}, {"name": "Otto Fjord", "plays": 31}],
                       "first": {"item": songs[back], "at": day.strftime("%Y-%m-01T09:00:00Z")}, "days": [600.0 * (at % 5) for at in range(28)]})
    lists = [{"id": f"DEMO-{at}", "name": name, "items": songs[at * 5:at * 5 + 9], "updated": stamp(days=at)} for at, name in enumerate(["Evening walk", "Focus", "Road trip"])]
    return {"version": 1, "exportedAt": stamp(), "library": {
        "liked": songs[:18], "playlists": lists, "history": history, "skips": [{"item": songs[7], "at": stamp(days=day)} for day in (1, 2, 3, 4)], "months": months,
        "smartPlaylists": [{"id": "SMART-1", "name": "Heavy rotation", "source": "Liked songs", "minimumPlays": 2, "order": "Most played", "limit": 50}],
        "deletedPlaylists": [{"playlist": {"id": "DEMO-9", "name": "Old mix", "items": songs[:3], "updated": stamp(days=9)}, "deleted": stamp(days=4)}],
        "bookmarks": [{"id": "MARK-1", "item": songs[1], "position": 21.0, "at": stamp(days=1)}], "later": songs[20:23], "hidden": songs[28:29], "snoozed": [{"item": songs[27], "until": stamp(days=-9)}],
        "dialSongs": songs[2:4], "recentSearches": ["harbour"], "followed": [{"kind": "artist", "title": "Mira Vale", "subtitle": "Artist", "browseId": "UCdemo0"}]}}


def fill():
    """Puts the library and four downloaded tones where the app keeps its own (the emulator has root)."""
    adb("root")
    time.sleep(4)
    adb("wait-for-device")
    adb("shell", "am", "force-stop", APP)
    kept = []
    here = Path("tour")
    (here / "songs").mkdir(parents=True, exist_ok=True)
    for number in range(4):
        sound = io.BytesIO()
        with wave.open(sound, "wb") as tone:
            tone.setnchannels(1), tone.setsampwidth(2), tone.setframerate(8000)
            tone.writeframes(b"".join(struct.pack("<h", int(6000 * math.sin(at * (220 + 60 * number) * math.tau / 8000))) for at in range(8000 * 40)))
        name = f"demo{number:07}.m4a"
        (here / "songs" / name).write_bytes(sound.getvalue())
        kept.append({"item": song(number), "file": name, "bytes": len(sound.getvalue()), "at": stamp(days=number)})
    (here / "songs" / "songs.json").write_text(json.dumps(kept))
    (here / "library.json").write_text(json.dumps(library()))
    (here / "download-lists.json").write_text(json.dumps([{"item": {"kind": "playlist", "title": "Evening walk", "browseId": "phone:DEMO-0"}, "songs": [song(number) for number in range(9)]}]))
    home = f"/data/data/{APP}/files"
    adb("shell", "rm", "-rf", f"{home}/songs", f"{home}/library.previous.json")
    adb("push", "tour/.", home)
    owner = adb("shell", "stat", "-c", "%U", f"/data/data/{APP}").strip()
    print(adb("shell", f"chown -R {owner}:{owner} {home} && restorecon -R {home} && ls -l {home} {home}/songs"))


def position():
    state = playing()
    return (state.group(1), int(state.group(2))) if state else ("NONE", 0)


def scrolled(name, times=1):
    for at in range(times):
        adb("shell", "input", "swipe", "500", "1900", "500", "500", "500")
        time.sleep(1.2)
        shot(f"{name}-{at + 2}")


def drawer(page, name=None, scrolls=0):
    while find("Back"):
        back()
    if tap("Menu", otherwise=(83, 190)) and (tap(page, last=True, seconds=6) or swiped(page)):
        time.sleep(1)
        shot(name or page.lower().replace(" ", "-").replace("'", ""))
        scrolled(name or page.lower(), scrolls)
        return True


def with_library():
    adb("shell", "settings", "put", "global", "hide_error_dialogs", "1")
    adb("shell", "am", "start", "-W", "-n", f"{APP}/.MainActivity")
    time.sleep(5)
    fill()
    adb("logcat", "-c")
    adb("shell", "am", "start", "-W", "-n", f"{APP}/.MainActivity")
    wait("Made for you", 60)
    time.sleep(3)
    shot("full-home")
    scrolled("full-home", 3)
    tap("Your Library")
    shot("full-library")
    tap("Evening walk", exact=False)
    shot("full-playlist")
    # A downloaded song plays from the phone, goes on by itself and with the display off.
    tap("Slow Harbour")
    time.sleep(4)
    kind, first = position()
    print("Downloaded song:", kind, first)
    if kind != "PLAYING":
        problems.append("A downloaded song did not play")
    shot("full-playing")
    adb("shell", "input", "keyevent", "223")
    time.sleep(42)
    session = adb("shell", "dumpsys", "media_session")
    kind, second = position()
    print("Display off:", kind, second)
    if kind != "PLAYING" or "Glass Rivers" not in session:
        problems.append("The next downloaded song did not start with the display off")
    adb("shell", "input", "keyevent", "224")
    adb("shell", "wm", "dismiss-keyguard")
    time.sleep(2)
    tap("Glass Rivers", last=True, otherwise=(400, 2120))
    time.sleep(2)
    shot("full-player")
    if tap("Open queue"):
        time.sleep(3)
        shot("full-queue")
        back()
    tap("More", last=True)
    shot("song-options")
    if swiped("More for this song"):
        shot("song-tastes")
        back()
    else:
        back()
    if find("Close"):
        tap("Close")
    # Song after song to the last one on the phone, some ends falling just as the app looks.
    heard = set()
    end = time.time() + 75
    while time.time() < end:
        heard.update(name for name in ("Glass Rivers", "Northern Lamps", "Copper Sky") if name in adb("shell", "dumpsys", "media_session"))
        if "Copper Sky" in heard:
            break
        time.sleep(2)
    if "Copper Sky" not in heard:
        problems.append(f"The downloaded songs stopped after {sorted(heard)}")
    tap("Pause", last=True)
    if position()[0] == "PLAYING":
        problems.append("Pause did not pause")
    back()
    tap("Heavy rotation", exact=False)
    shot("smart")
    if tap("Edit"):
        shot("smart-rules")
        scrolled("smart-rules")
        back()
    back()
    drawer("Your stats", "full-stats", 6)
    drawer("Downloads", "full-downloads")
    if tap("Lists"):
        shot("full-download-lists")
    for page in ("What's new", "Listen later", "Bookmarks", "Wake-up alarm", "Recently deleted", "Listening history", "Hidden"):
        drawer(page)
    drawer("Settings", "full-settings")
    for group in ("Playback & lyrics", "Downloads & storage", "Home & Library", "Privacy & history", "Backup & restore", "Account & sync", "About & diagnostics"):
        if tap(group):
            shot("settings-" + group.split()[0].lower())
            back()
    if tap("Home & Library") and tap("Home's sections"):
        shot("edit-home")
        back()
    for choice in ("Smart playlist", "Radio from artists you choose", "Import"):
        tap("Create")
        tap(choice)
        shot("create-" + choice.split()[0].lower())
    drawer("Your stats", "stats-again")
    if tap("More"):
        shot("stats-more")
        if tap("Quiz"):
            shot("quiz")
            back()
    for at in range(6):
        if find("Your year"):
            break
        adb("shell", "input", "swipe", "500", "600", "500", "1500", "400")
        time.sleep(1)
    if tap("Your year"):
        shot("year")
        back()
    drawer("Downloads", "downloads-again")
    # Without a connection: downloaded songs still play, and the others say why not.
    adb("shell", "cmd", "connectivity", "airplane-mode", "enable")
    time.sleep(4)
    tap("Home")
    tap("Home")
    shot("offline-home")
    drawer("Downloads", "offline-downloads")
    tap("Songs")
    tap("Copper Sky")
    time.sleep(3)
    if position()[0] != "PLAYING":
        problems.append("A downloaded song did not play offline")
    shot("offline-playing")
    adb("shell", "cmd", "connectivity", "airplane-mode", "disable")


{"new": as_new, "library": with_library}[sys.argv[2]]()
log = adb("logcat", "-d")
(out / "log.txt").write_text("\n".join(line for line in log.splitlines() if re.search(r"Encore|AndroidRuntime|chromium|cr_", line))[-200000:], encoding="utf-8")
if "FATAL EXCEPTION" in log and APP in log[log.find("FATAL EXCEPTION"):][:2000]:
    problems.append("The app crashed")
    print(log[log.find("FATAL EXCEPTION"):][:3000])
print("\n".join(problems) or "Every page opened")
sys.exit(bool(problems))
