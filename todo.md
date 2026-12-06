# To do

## Phase 0 gate: device checks (Akshat, on the phone)

Install the phase 0 IPA (setup.md), sign in with the spare Google account, then:

1. **No ads:** play about 30 songs across a few playlists and radios. Tests shows *Ads that
   still started* at 0, or every one ended muted and skipped. Compare once with Ad removal off to
   confirm ads normally appear.
2. **Plays while locked:** start a playlist, lock the phone and leave it 30+ minutes, including
   song changes; also switch to other apps. Passing: *Longest unbroken background play* passes
   30 min. Unplug headphones once (it should pause and stay paused). If it fails, repeat with
   *Silent keep-alive audio* off to see which layer matters.
3. **Lock-screen buttons:** play/pause, next, previous and scrubbing from the lock screen and
   Control Center, with artwork; next skips exactly one song. If they misbehave, turn off
   *App's own lock-screen controls* and try WebKit's.
4. **Sign-in:** the spare Google account signs in inside the app and stays signed in after the
   app is closed and reopened.

Report the counters and anything odd; a failed check gets a fix build before phase 1.

## Phase 1: core app

- Mockups of home, search, full player, queue and library beside the YouTube Music page, with
  synthetic data (`mockups/phase1.html`, waiting for Akshat's picks: home layout, player
  layout, accent, appearance); build after Akshat picks.
- Hide the page behind the native screens, keeping it in the window hierarchy.
- Search, browse and radio through the page's own session; parsers from Kaset with credit.
- Local library: likes, playlists, history on the phone.

## Phase 2: extras (features.md)

- Mixes and Spotify import; synced lyrics (approve LRCLIB); stats, weekly recap and streaks;
  Watch remote and App Intents.

## Phase 3: hardening

- Remote page-script updates from Akshat's GitHub with a pinned hash (approve the request).
- Scheduled CI check that ads stay removed and playback starts.
