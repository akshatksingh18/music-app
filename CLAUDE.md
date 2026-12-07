# Music App

Akshat's personal iPhone music app: YouTube Music without ads, in a Spotify-style app. It
runs YouTube Music's own web player inside the app, removes the ads and keeps playing in the
background the way Brave does, and (from phase 1) draws its own native screens on top. Sideloaded
with a free Apple ID; for Akshat's own use only, never distributed.

**Status:** 0.13.0 (build 13) is staged for install (`setup.md`), as two IPAs: the plain one now,
the one with the Control Center controls once WHOOP's slot is free. Built so far: the phase 1 native screens
(mockup picks A, A, teal, dark) plus pages, Spotify-style LRCLIB lyrics, sleep timer, search
suggestions, stats with a weekly recap, Made for you, Spotify import, swipe to queue, Siri and
Shortcuts actions, icon quick actions, library backup (manual and daily automatic), car mode,
hidden songs, playlist upgrades and suggestions, lyrics timing, a private session and followed
artists' new releases, the 0.12.0 audit fixes (phone-list Previous, Shuffle and Repeat, plays
after 30 s, resume position, artwork cache, offline recovery, Jump back in, saved albums), the
offline test and the controls, built with the free hand Akshat gave. Akshat tests everything together;
its checks and the four phase 0 device checks in `todo.md` are not reported yet, and a failed
check gets a fix build first. Build 4 ran on the phone: the page loaded, the spare account
signed in, music played.

## Files

- `architecture.md` — read before any design or code choice: how it works, the decisions and
  why, and the code map.
- `features.md` — read before adding or changing a feature: accepted scope and what is out.
- `todo.md` — read before planning work: the phase 0 device checks, then the phases after it.
- `setup.md` — read before building, signing or installing: identity, CI, sideloading, the test
  procedure and the current build.
- `project.yml` — XcodeGen spec: the app and controls targets, bundle IDs, version, Info.plist keys. CI generates the
  Xcode project from it; never commit a generated `.xcodeproj`.
- `MusicApp/` — Swift source: `App/` (entry, shared model, tabs, Siri and Shortcuts actions,
  quick actions, Tests panel), `Catalog/` (catalogue requests, playing, up-next, the phone
  library store, the LRCLIB lyrics client), `Screens/` (Home, Search, Library, player, car mode,
  queue, settings, shared components), `Player/` (web player, bridge, lock screen, keep-alive,
  crash recorder, test counters, the offline test).
- `Shared/` — the remote-control App Intents (play/pause, next, previous, like), compiled into
  the app and the controls extension.
- `MusicControls/` — the Control Center and lock-screen controls extension (WidgetKit).
- `MusicCore/` — Swift package of pure logic (playback intent, keep-alive policy, background
  watchdog, restore point, YouTube Music response parser, phone library, its backup and merge,
  and up-next); its tests
  and anonymous response fixtures (`Tests/MusicCoreTests/Fixtures/`) run on Linux in CI.
- `Web/` — the scripts injected into the YouTube Music page (including `api.js`: catalogue
  requests with the page's session, starting songs, the app's up-next) and the request
  blocklist; bundled into the app as a folder.
- `Support/` — `Info.plist` (background audio, which Xcode cannot generate) and
  `ControlsInfo.plist` (the controls extension point).
- `mockups/phase1.html` — phase 1 screen mockups with synthetic data and switchable choices; open
  it in a browser. The current-page screenshot beside them stays in untracked `local/`.
- `scripts/check-app.py` — bundle and IPA check (`--controls` for the IPA with the extension); runs in CI.
- `tests/web.test.mjs` — Node tests for the page scripts; runs in CI on Linux.
- `.github/workflows/ios.yml` — workflow lint and web tests on Linux, then the macOS build that
  publishes the IPA and dSYM as a private release; `.github/actionlint.yaml` declares its runner label.

## Working agreement

- **Personal use only:** this goes against YouTube's terms. Never publish the app, its IPA or
  the repository; the repository stays private.
- **Spare Google account only:** never sign Akshat's main Google account into the app. Cookies,
  account names and the on-phone test log never go into the repository, docs or chat.
- **Cloud builds:** there is no local Mac. Builds run on GitHub Actions macOS; the repository is
  private, so keep macOS jobs short (minutes count ten times).
- **Mockups before UI:** phase 1 screens and every later screen change are shown as full-page
  mockups with synthetic data first; build only after Akshat picks.
- **Ask first** before adding a dependency or a new network request beyond YouTube Music's own
  page, the artwork it names and LRCLIB lyrics (approved; title, artist, album and length only).
  Remote script updates and similar are each a decision.
- Page-script changes keep `tests/web.test.mjs` passing and add tests for new logic. Every
  wrapper of a page function is tested by calling through it in the fake page there; a named
  function expression sees its own name, so a wrapper never shares the original's name.
- Index every new working file under `## Files` in the same edit, and update the owning doc with
  each material change.
