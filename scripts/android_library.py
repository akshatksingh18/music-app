"""The made-up library `android-screens.py` puts in the app."""
from datetime import datetime, timedelta, timezone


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
    lists = [{"id": f"DEMO-{at}", "name": name, "items": songs[at * 5:at * 5 + 9], "updated": stamp(days=at), **({"folder": "Trips"} if at == 2 else {})} for at, name in enumerate(["Evening walk", "Focus", "Road trip"])]
    return {"version": 1, "exportedAt": stamp(), "library": {
        "liked": songs[:18], "playlists": lists, "history": history, "skips": [{"item": songs[7], "at": stamp(days=day)} for day in (1, 2, 3, 4)], "months": months,
        "smartPlaylists": [{"id": "SMART-1", "name": "Heavy rotation", "source": "Liked songs", "minimumPlays": 2, "order": "Most played", "limit": 50}],
        "deletedPlaylists": [{"playlist": {"id": "DEMO-9", "name": "Old mix", "items": songs[:3], "updated": stamp(days=9)}, "deleted": stamp(days=4)}],
        "bookmarks": [{"id": "MARK-1", "item": songs[1], "position": 21.0, "at": stamp(days=1)}], "later": songs[20:23], "hidden": songs[28:29], "snoozed": [{"item": songs[27], "until": stamp(days=-9)}],
        "dialSongs": songs[2:4], "recentSearches": ["harbour"], "saved": [{"kind": "album", "title": "Otto Sessions", "subtitle": "Otto Fjord", "artist": "Otto Fjord", "browseId": "MPREdemo3"}],
        "pins": [{"kind": "playlist", "title": "Harbour mix", "subtitle": "Made up", "browseId": "VLdemo"}], "followed": [{"kind": "artist", "title": "Mira Vale", "subtitle": "Artist", "browseId": "UCdemo0"}]}}
