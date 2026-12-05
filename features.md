# Features

## Phase 0 test build (built)

- YouTube Music's mobile site in the app, signed in with a spare Google account.
- Ad removal in four layers (architecture.md), switchable for comparison.
- Plays on with the phone locked or another app open: resumes pauses and undoes mutes the page
  did not ask for, keeps the app running with a silent loop, presses play when music stops on its
  own, and reopens the last song where it was if iOS ends the page. Pauses for headphones out,
  calls that do not resume, and his own pauses.
- Lock-screen and Control Center title, artist, artwork, play/pause, next, previous and scrubbing,
  switchable against WebKit's own.
- Tests panel: songs started, ad data removed, ads detected and how they ended, the longest
  unbroken background play, keep-alive state, resumes, unmute fixes, watchdog presses, page
  reloads and reopenings, lock-screen presses (app and WebKit), switches for ad removal, own
  lock-screen controls and keep-alive, and a log kept on the phone.

## Accepted scope after phase 0

- **Phase 1, core:** own screens in a plain style: home, search, full player, queue, library
  (likes, playlists, history) stored on the phone. Mockups first.
- **Phase 2, extras Akshat picked:**
  - Mixes from his listening (Daylist / Discover-style) and Spotify import from a Spotify data
    export.
  - Synced lyrics from LRCLIB (a network request to approve when built).
  - Listening stats, a weekly recap and streaks, in a plain style.
  - Apple Watch remote (skip, like, now playing) and App Intents for Shortcuts and the icon's
    long press.
- **Phase 3, hardening:** page scripts updated from Akshat's own GitHub without a reinstall,
  checked by a pinned hash (a network request to approve); a scheduled CI check that ads and
  playback still work.

## Out

- CarPlay: needs an Apple entitlement a free Apple ID cannot get.
- Offline downloads: the web player streams only; would need stream extraction.
- iCloud sync and push: not available to a free Apple ID.
- Crossfade: needs two players; later, if wanted.
