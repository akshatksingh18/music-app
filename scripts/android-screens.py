"""Opens the Android app's pages in the CI emulator: `python3 scripts/android-screens.py OUT new|library|menus|pages`.
`new` is a new app, `library` one with a made-up library whose downloads are plain tones, so playing, the
queue and offline use are tested without YouTube. `menus` opens every
menu and smaller page with that library, `pages` search, artists and Settings. Keeps a picture of each and fails when the app crashes, a page does not open or YouTube Music's
catalogue does not load. Signed out; a song that a runner's address may not play is only reported."""
import io
import json
import math
import re
import struct
import sys
import time
import wave
from pathlib import Path

from android_library import library, song, stamp
from android_phone import APP, adb, back, find, hold, nodes, out, playing, problems, seek, shot, swiped, tap, wait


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
    wait("Artists", 30)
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
    # Back up to the top: one pull more would close the player.
    for _ in range(4):
        if find("Close"):
            break
        adb("shell", "input", "swipe", "500", "1100", "500", "1700", "500")
        time.sleep(1)
    if tap("Open queue"):
        time.sleep(4)
        shot("queue")
        back()
    if tap("More", last=True):
        shot("options")
        # Without an artist's page, as for a song that did not play, the menu names the artist.
        if swiped("Go to artist" if find("Go to artist") else "More by Daft Punk, Pharrell Williams & Nile Rodgers"):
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
        tap("Create", last=True)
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
        # A slow emulator can read the start of a scroll as a long press.
        if find("Close sheet"):
            back()
        shot(f"{name}-{at + 2}")


def drawer(page, name=None, scrolls=0):
    while find("Back"):
        back()
    if tap("Menu", otherwise=(83, 190)) and (tap(page, last=True, seconds=6) or swiped(page)):
        time.sleep(1)
        shot(name or page.lower().replace(" ", "-").replace("'", ""))
        scrolled(name or page.lower(), scrolls)
        return True


def open_filled():
    adb("shell", "settings", "put", "global", "hide_error_dialogs", "1")
    adb("shell", "am", "start", "-W", "-n", f"{APP}/.MainActivity")
    time.sleep(5)
    fill()
    adb("logcat", "-c")
    adb("shell", "am", "start", "-W", "-n", f"{APP}/.MainActivity")
    wait("Your Library", 60)
    time.sleep(3)


def with_library():
    open_filled()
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
    if swiped("Hide or snooze"):
        shot("song-tastes")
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
    if seek("Heavy rotation"):
        tap("Heavy rotation")
        shot("smart")
        if tap("More") and tap("Edit rules"):
            shot("smart-rules")
            scrolled("smart-rules")
            back()
        back()
    drawer("Your stats", "full-stats", 6)
    drawer("Downloads", "full-downloads")
    if tap("Songs", last=True):
        shot("full-download-songs")
    for page in ("What's new", "Listen later", "Bookmarks", "Wake-up alarm", "Recently deleted", "Listening history", "Hidden"):
        drawer(page)
    drawer("Settings", "full-settings")
    for group in ("Playback & lyrics", "Downloads & storage", "Home & Library", "Privacy & history", "Backup & restore", "Wake-up alarm", "Account & sync", "About & diagnostics"):
        if tap(group):
            shot("settings-" + group.split()[0].lower())
            back()
    for choice in ("New smart playlist", "Radio from artists", "Import from Spotify or CSV"):
        while find("Back") or find("Cancel"):
            back()
        tap("Create")
        tap(choice)
        shot("create-" + choice.split()[-1].lower())
    while find("Back") or find("Cancel"):
        back()
    drawer("Your stats", "stats-again")
    if tap("Quiz"):
        shot("quiz")
        back()
    drawer("Downloads", "downloads-again")
    # Without a connection: downloaded songs still play, and the others say why not.
    adb("shell", "cmd", "connectivity", "airplane-mode", "enable")
    time.sleep(4)
    tap("Home")
    tap("Home")
    shot("offline-home")
    drawer("Downloads", "offline-downloads")
    tap("Songs", last=True)
    tap("Copper Sky")
    time.sleep(3)
    if position()[0] != "PLAYING":
        problems.append("A downloaded song did not play offline")
    shot("offline-playing")
    adb("shell", "cmd", "connectivity", "airplane-mode", "disable")


def sheet(name):
    shot(name)
    adb("shell", "input", "swipe", "500", "2000", "500", "900", "300")
    time.sleep(1)
    shot(name + "-2")
    back()


def menus():
    open_filled()
    tap("Your Library")
    for part in ("Playlists", "Downloaded", "Albums", "Artists", "Songs"):
        if tap(part):
            shot("library-" + part.lower())
            back()
    tap("Grid view")
    shot("library-grid")
    tap("List view")
    if tap("Recents"):
        shot("library-sort")
        back()
    for name in ("Evening walk", "Liked songs", "Harbour mix"):
        if hold(name):
            sheet("hold-" + name.split()[0].lower())
    if seek("Trips"):
        hold("Trips")
        shot("hold-folder")
        back()
        tap("Trips")
        shot("folder")
        back()
    if tap("Search Library"):
        shot("library-search")
        tap("Songs, playlists, albums, artists", otherwise=(540, 330))
        adb("shell", "input", "text", "harbour")
        time.sleep(2)
        shot("library-search-results")
        back()
        if find("Back"):
            back()
    tap("Your Library")
    tap("Evening walk")
    for button in ("More", "Sort"):
        if tap(button, exact=button == "More"):
            sheet("playlist-" + button.lower())
    if tap("Edit"):
        shot("playlist-select")
        back()
    if tap("More") and swiped("Insights"):
        shot("insights")
        scrolled("insights", 2)
        back()
    if tap("Add"):
        time.sleep(3)
        shot("add-songs")
        back()
    tap("Your Library")
    tap("Your Library")
    tap("Liked songs")
    shot("liked-page")
    if hold("Glass Rivers"):
        sheet("hold-song")
    for option, wanted in (("Add to playlist", "save-to"), ("Song credits", "credits"), ("Share as picture", "card"), ("QR code", "code")):
        if hold("Glass Rivers") and swiped(option):
            time.sleep(4)
            shot(wanted)
            back()


def pages():
    open_filled()
    if seek("Made for you", last=True):
        place = find("Show all")
        shot("home-mixes")
        if place:
            tap("Show all")
            shot("made-for-you")
            back()
    tap("Search", last=True)
    time.sleep(8)
    shot("browse")
    if tap("Chill", seconds=25):
        time.sleep(8)
        shot("mood")
        back()
    tap("What do you want to listen to?", otherwise=(540, 330))
    shot("recents")
    adb("shell", "input", "text", "downloads")
    time.sleep(3)
    shot("search-shortcut")
    tap("Clear")
    adb("shell", "input", "text", "daft%spunk")
    time.sleep(4)
    adb("shell", "input", "keyevent", "66")
    wait("Artists", 30)
    time.sleep(6)
    shot("artist-results")
    for part in ("Albums", "Playlists", "Videos"):
        if tap(part, last=True):
            time.sleep(5)
            shot("results-" + part.lower())
            tap(part)
    if tap("Daft Punk", last=False, exact=True):
        wait("Popular", 40)
        time.sleep(4)
        shot("artist-page")
        if tap("More", last=False):
            sheet("artist-menu")
        scrolled("artist-page", 5)
        while find("Back"):
            back()
        tap("Albums", last=True)
        if tap("Random Access Memories", 20):
            time.sleep(8)
            shot("album")
            if tap("More", last=False):
                sheet("album-menu")
            back()
    while find("Back"):
        back()
    tap("Your Library")
    drawer("Settings", "settings")
    tap("Search settings")
    adb("shell", "input", "text", "sleep")
    time.sleep(2)
    shot("settings-search")
    back()
    if find("Back"):
        back()
    drawer("Settings", "settings-home")
    if tap("Home & Library"):
        scrolled("settings-library", 2)
        if seek("Order of sections"):
            tap("Order of sections")
            shot("home-order")
            back()
    drawer("Your stats", "stats")
    if seek("Months", 16):
        scrolled("months", 1)


{"new": as_new, "library": with_library, "menus": menus, "pages": pages}[sys.argv[2]]()
log = adb("logcat", "-d")
(out / "log.txt").write_text("\n".join(line for line in log.splitlines() if re.search(r"Encore|AndroidRuntime|chromium|cr_", line))[-200000:], encoding="utf-8")
if "FATAL EXCEPTION" in log and APP in log[log.find("FATAL EXCEPTION"):][:2000]:
    problems.append("The app crashed")
    print(log[log.find("FATAL EXCEPTION"):][:3000])
print("\n".join(problems) or "Every page opened")
sys.exit(bool(problems))
