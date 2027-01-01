# Encore

Akshat's personal iPhone music app: YouTube Music without ads, in a Spotify-style app. It
runs YouTube Music's own web player inside the app, removes the ads and keeps playing in the
background the way Brave does, and (from phase 1) draws its own native screens on top. Sideloaded
with a free Apple ID; for Akshat's own use only, never distributed.

**Status:** nine views, grouped Settings, shortcuts and playlist insights await phone checks.
Daily driver in `setup.md`. Verification and phone checks in `todo.md`.

## Files

- `architecture.md` — read before any design or code choice: how it works, the decisions and
  why, and the code map.
- `features.md` — read before adding or changing a feature: accepted scope and what is out.
- `todo.md` — read before planning work: the phase 0 device checks, then the phases after it.
- `setup.md` — read before building, signing or installing: identity, CI, sideloading, the test
  procedure, the current build and the Recognize and play Shortcut.
- `project.yml` — XcodeGen spec: the app and controls targets, bundle IDs, version, Info.plist keys. CI generates the
  Xcode project from it; never commit a generated `.xcodeproj`.
- `MusicApp/` — Swift source: `App/` (entry, shared model, tabs, Siri and Shortcuts actions,
  quick actions, Tests panel), `Catalog/` (catalogue requests, playing, up-next, the phone
  library store, the LRCLIB lyrics client, the ListenBrainz scrobbler, account sync), `Screens/`
  (Home, Search, Library, player, car mode, queue, settings, shared components,
  `MixedLibrary`, `ButtonStyles` (every plain button uses `.tap`, main ones `mainButton()`), `PlayShuffleButtons`, `PlayingMarks`, `PlaylistAvailability`, `OfflineLists`, `OptionSheet` (every menu: the sheet, its rows, groups, choices and long press), `SongOptions`,
  `SideDrawer`, `DirectedPan`, `HomeView` with `ShelfView` and `ShownSections`, `BrowseTiles`, `SearchResultList`,
  `LocalPlaylistOptions`, `AddSongsView`, `ArtistView`, `LyricsScreen`, `LyricsPicker`, `QueueRows`, `SaveSongView`, `SongCreditsView`, `WhatsNewView`, `HoldToWind`, `CreateCard`, `ListTitleBar`, `PlayerSlimBar`, `PlaylistCover`, `SearchPages`, `QuickLinks`, `TileColors`, `HomeCards`, `LibraryBackupSection`, `JumpToPlaying`, `RepeatPartViews`, `ArtistRadioView` and `SleepOptions`), `Player/` (web
  player, bridge, lock screen, keep-alive, crash recorder, test counters, saving songs, the
  download queue and its hidden page, downloads and their player, SponsorBlock skips).
- `android/` — the Android app (Kotlin, Jetpack Compose): the iPhone app's screens and features over the same
  page scripts (`Web/`) and backup file. `Page` hosts the hidden page, `Player` the queue,
  `PlaybackService` background play and the lock screen, `Store` the library, `Parser` the
  catalogue (tested on MusicCore's fixtures); the other files are screens, one file per page or group of pages. `certificate.pem` is
  the public half of its signing key, which stays in ignored `local/android/`.
- `scripts/sign-apk.py` — signs the APK on Akshat's computer; `scripts/android-screens.py` opens
  the pages in an emulator, with `android_phone.py` (pressing and pictures) and `android_library.py`
  (the made-up library); `.github/workflows/android.yml` tests, builds and keeps the APK
  encrypted for that key.
- `Shared/` — the remote-control App Intents (play/pause, next, previous, like), compiled into
  the app and the controls extension.
- `MusicControls/` — the Control Center and lock-screen controls extension (WidgetKit).
- `MusicCore/` — Swift package of pure logic (playback intent, keep-alive policy, background
  watchdog, restore point, YouTube Music response parser, phone library, its backup and merge,
  up-next, account sync, `ListeningSearch`, `ListeningShortcuts`, `SongMembership`, `HistoryDay`, `OfflineGroup`, `OfflineCheck`, `RepeatPart`, `LyricsSearch`, `ArtistRadio`, `TileColor`, `AlbumRecordings`, `MusicLink`, offline takes and
  the WebM-to-CAF repackager, with `ListeningFlowTests` for the new views’ rules); its tests and anonymous
  or synthetic fixtures (`Tests/MusicCoreTests/Fixtures/`) run on Linux in CI.
- `UITests/` — the simulator screen test: opens the screens with a made-up library
  (`MusicApp/App/DemoLibrary.swift`, simulator only) and checks each page ends above the mini player
  (`ScreenTests`); `PageTests` walks every other page, menu and option; `ActionTests` presses the options and checks what they do; `FindingTests` the ways back to a song. `ScreenCase` is what they share.
- `.github/workflows/screens.yml` — runs it by hand or on a `ui-check/**` branch; its screenshots
  are the run's artifact for three days.
- `Web/` — the scripts injected into the YouTube Music page (including `api.js`: catalogue
  requests with the page's session, starting songs, the app's up-next; `offline.js`,
  `download.js` and `wholefile.js` for Downloads; `sabrtest.js`, the whole-song SABR fetch, with
  `sabrlib.js`, googlevideo's stream client bundled, MIT) and the request blocklist; bundled as
  a folder.
- `Support/` — `Info.plist` (background audio, which Xcode cannot generate) and
  `ControlsInfo.plist` (the controls extension point).
- `mockups/phase1.html` — phase 1 screen mockups with synthetic data and switchable choices; open
  it in a browser. `mockups/redesign.html` — the redesign (all main screens, synthetic data,
  switches), built with the chosen options. `mockups/spotify-look.html` — the prior look beside a
  Spotify-style colour and layout pass (Home, Library, player, album), built with the chosen
  options. The current-page screenshot beside them stays in untracked `local/`.
- `mockups/listening-flows.html` — nine interactive comparisons with fictional music, offline
  simulation and research links. The first choices, teal and Offline check (`#ideas`) are
  approved. Play once and Finish on time are out of scope.
- `mockups/shorter-paths.html` — Settings, Home, Search, Your Library and Now Playing
  shortcuts, all first choices in teal. Both comparisons use `mockups/listening.css` for layout and
  `mockups/listening-ui.js` for shared icons, sample music and screen components.
- `mockups/tidy-tiles.html` — Home, Search and Your Library beside a colourful pass: tiles, page end and
  colour strength, built with Colour posters and Fade. Uses the same shared CSS and script.
- `mockups/app-icon.html` — four original icon and name options; built: Encore, in
  `MusicApp/Assets.xcassets`, drawn by `scripts/make-icon.py`.
- `mockups/spotify-match.html` — every main page of build 194 beside a full Spotify layout, thirteen
  pages, both phones interactive, with switches for colour, player and the top-left button; built
  with teal, the cover-colour player and the round picture with its side drawer. `spotify-match.js` holds the pages and notes, `spotify-match-parts.js` the
  icons, covers and made-up music, `spotify-match.css` both looks.
- `scripts/check-app.py` — bundle and IPA check (`--controls` for the IPA with the extension); runs in CI.
- `scripts/check-docs.py` — fails on history in the standard docs, warns about source files over
  500 lines; runs on every push (`.github/workflows/docs.yml`).
- `scripts/live-check.mjs` — the daily live check (`.github/workflows/live-check.yml`): YouTube
  Music in WebKit with the page scripts, signed out; fails on an ad, no playback or a missed
  seek. CI only.
- `scripts/write-script-manifest.py` — writes the page-script hashes CI publishes for updates.
- `scripts/sabrlib-entry.mjs` — what `Web/sabrlib.js` bundles from googlevideo 5.2.0, and how to
  rebuild it (outside the repository).
- `scripts/check-opus.swift` — on the macOS runner, proves Apple's decoder plays the repackaged
  Opus fixture; `scripts/make-opus-fixture.py` writes that synthetic fixture.
- `tests/web.test.mjs` — Node tests for the page scripts; runs in CI on Linux.
- `.github/workflows/ios.yml` — workflow lint and tests on Linux beside the macOS build; its IPA
  and dSYM release stays a draft, marked passed once both pass, which also publishes the page
  scripts; `.github/actionlint.yaml` declares its runner label.

## Working agreement

- **Personal use only:** this goes against YouTube's terms. The repository is public (Akshat's
  choice, for free CI minutes); the app and its IPAs are never published: every release stays a
  draft, which only the owner sees. Never publish a release or share an IPA.
- **Spare Google account only:** never sign Akshat's main Google account into the app. Cookies,
  account names and the on-phone test log never go into the repository, docs or chat.
- **Cloud builds:** there is no local Mac. Builds run on GitHub Actions macOS, free on standard
  runners for a public repository; still keep macOS jobs short.
- **Mockups before UI:** phase 1 screens and every later screen change are shown as full-page
  mockups with synthetic data first; build only after Akshat picks.
- **Ask first** before adding a dependency or a new network request beyond YouTube Music's own
  page, the artwork it names, LRCLIB lyrics (approved; title, artist, album and length only)
  SponsorBlock (approved; a 4-character hash prefix of the video ID only) and ListenBrainz
  scrobbling (approved; finished songs, with Akshat's token, once he connects it), page-script
  updates (approved; the public `web-scripts` branch of this repository, no cookies),
  whole-file downloads (approved; the download page refetches its own signed audio address),
  account sync (approved, when turned on in Settings; likes, playlists and saved lists written to
  the spare account through the page with the website's own like, playlist create, edit and
  delete requests, paced) and whole-song SABR downloads (approved; the download page asks the
  page's own SABR stream for the whole song with its own token, through googlevideo).
  Similar requests are each a decision.
- Page-script changes keep `tests/web.test.mjs` passing and add tests for new logic. Every
  wrapper of a page function is tested by calling through it in the fake page there; a named
  function expression sees its own name, so a wrapper never shares the original's name.
- Index every new working file under `## Files` in the same edit, and update the owning doc with
  each material change. Split a source file by subject when a change takes it past 500 lines.
