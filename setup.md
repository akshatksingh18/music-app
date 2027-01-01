# Setup

Current: build 210 (0.140.0) from `228acba`, release `build-210`, in
`../final-ipas/music-app/testing/`: `MusicApp-0.140.0-210-228acba433b3.ipa` (SHA-256
`7768ae5c…2009200`, staged in Downloads) and `…-controls.ipa` (`7801e2a8…0366494`), dSYM UUID
`84B5BB14-B860-3336-98EE-83F7E1F24220`; [CI](https://github.com/akshatksingh18/music-app/actions/runs/52201423431)
passed with 458 MusicCore tests, 68 web tests, the Apple decoder check and both IPA checks; the simulator [screen test](https://github.com/akshatksingh18/music-app/actions/runs/52200654079)
passed for the main pages, the library pages, menus and options, in separate runs, and for an artist and the player online.
The downloaded archives match the draft checksums. On the spare iPhone (iOS 27.3.1) swipes on the
artwork, mini player and car mode change the song, also late in one and over a button. Passed there on build 210: the Encore name and icon on the Home Screen, with history and sign-in kept by the update. On build 209: the bar's button back to the song playing, on an album. On build 207: repeating a part of a streamed and a downloaded song, also at 1.5× and in the background, a radio from two artists, lyrics hidden, shown again and found in Library's search, and the explicit marks. On build 205: holding Next or Previous winds the song, which plays on, and a tap still skips; What's new with a followed artist's releases; songs selected on an online album play next in order; Find in history; Liked songs' sort kept across a relaunch; Edit Speed dial. On build 198: the
side drawer swipes, the player closed by a slow pull and a quick flick, Pause and resume on
an album, Pause on an artist, a playlist and Liked songs, the name in the player, the notices, category colours and Search's title. Passed there
on build 204: covers sliding in on an artwork swipe, a YouTube Music playlist sorted by title and played in that order,
Shuffle again, a song kept in Speed dial, history by day, song credits, downloads paused across a relaunch, and Storage. On build 203: an album with music videos plays and downloads its own recordings, the next song follows also when locked, the album
playing is named and marked after a relaunch and carries on, Other lyrics (pick and undo), pasted song and playlist links, and an
artist's releases show what plays and is downloaded. On build 202: five downloads started while a song plays, which keeps playing. On build 201: the marks on the album playing,
pictures of an album and an artist, and a 5-minute sleep timer.

Installed build 185 (0.125.0, `8dc365e`) remains recoverable from draft `build-185`
(plain SHA-256 `639c4a9e…126d7f3`, controls `78882e53…68de6e2`, dSYM
`92E70E6A-AD57-379B-BDD3-0A4B5270CA94`). Overlapping downloads still need phone checks.
On the phone (iOS 27), with earlier
builds: the page loads, the spare account signs in, songs keep playing with *Silent keep-alive
audio* on, the core checks (ads, locked playback, lock-screen buttons, staying signed in) pass,
and whole songs saved from the page, repackaged as CAF, play in airplane mode (build 16).
Build 25's downloads (with Smart downloads and Storage), offline mode, data saver, See all,
hidden artists, Undo, Share lyrics, Resume on reconnect, the kept queue, sleep by songs, play
counts, Play my downloads, whole-list actions, Find, the mini player menu, liked mixes,
duplicates, song lists, Siri by artist, long mixes, Continue, playlist sort, Months, picking
songs, cover photos and the Next line await the checks in `todo.md`.

## Identity

- Display name `Encore`; the project, repository and file names stay `MusicApp`. Source bundle ID `com.akshat.personal.musicapp`; the signer may add a
  team suffix. Record the final signed ID only in local, untracked notes.
- Version and build: `project.yml`. Every new IPA gets a new build number.

## Toolchain and CI

- No local Mac. Windows for editing; GitHub Actions for builds. `.github/workflows/ios.yml` runs
  on every push except docs-only ones, on pull requests and on demand:
  - Linux, at the same time as the macOS build: actionlint (the pinned release binary, checked
    against its SHA-256), `node --check` on every page script, `node --test tests/web.test.mjs`
    (the runner's Node), `swift test --package-path MusicCore` (the runner's Swift; a build
    cache would not help, as checkout gives every file a new timestamp).
  - The `xcode-27` image, Xcode 27.2 (the phone runs iOS 27; see `architecture.md` → Decisions)
    and XcodeGen 2.46.0, pinned in the workflow (its
    label is declared in `.github/actionlint.yaml`): generate the project,
    build the Release device app unsigned, ad-hoc sign it and its controls extension without
    entitlements, check both IPAs (with and without the extension) with `scripts/check-app.py`,
    and on pushes to `main` upload both IPAs, dSYM zip (to read
    MusicApp's frames in a crash report), `SHA256SUMS` and `build-info.txt` (with the dSYM UUID) as the draft release `build-<build number>` (a rerun
    replaces its files and clears its passed line). Releases always stay drafts, which only the
    owner sees, so the IPAs stay private in the public repository; a last Linux job adds
    "Checks and build passed." to the notes once the checks and the build both pass, and
    publishes `Web/` with its hashes on the `web-scripts` branch (never an older build), which
    phones on older builds fetch (`architecture.md` → Decisions). Not an Actions artifact: the
    account's artifact storage quota is shared and was full.
- `.github/workflows/live-check.yml` runs daily (and on demand) on Linux: pinned Playwright
  1.66.0 opens YouTube Music in WebKit as an iPhone, signed out, with the page scripts and
  blocklist, and plays one song, then seeks in it (`scripts/live-check.mjs`). An ad, no
  playback or a seek that misses fails it
  (GitHub emails the owner); a sign-in or bot wall is a warning.
- **Staging, only when Akshat will install** (he asks, or a batch ends): every build is tested
  in CI, but only the one he installs is downloaded.
  `../final-ipas/stage-music-app.ps1 [-Build <n>]` takes the newest passed build (or that
  one; it refuses one without the passed line, and any published release), checks
  `SHA256SUMS`, puts the plain IPA in Downloads\IPAs, recycles the older testing folder, updates the Current line below, `final-ipas/README.md` and
  `.handoff.md`, commits this file, pushes it after the privacy gate (left local while code
  commits wait) and refreshes the vault. Run it with the PowerShell tool.
- `origin` is the public `akshatksingh18/music-app` (public for free Actions minutes; standard
  runners cost nothing there). A build takes a few minutes, so avoid pushes that only trigger
  rebuilds. GitHub sometimes gives no macOS runner ("not acquired by Runner"); rerun the
  failed job (`gh run rerun <id> --failed`), which costs nothing until it starts. Commits use the GitHub noreply address, set in this repo's local Git config.
- `.github/workflows/docs.yml` runs `scripts/check-docs.py` on every push, docs-only ones
  included (so never mark a push `[skip ci]`): it fails on history in the standard docs and warns
  about source files over 500 lines.
- Locally only quick checks run: `node --test tests/web.test.mjs` and `python -I scripts/check-docs.py`.

## Signing and install

- Free Apple Personal Team; no entitlements are needed, so any free signer works.
- **Signer: IPA Installer** (`../ipa-installer/`), which installs each staged build and renews it before
  the seven-day signature lapses. Never start Sideloadly's daemon: its automatic refresh puts its own
  old file over the installed build. Default automatic bundle ID; record the final signed ID only in
  local, untracked notes. Fallback: Impactor (`../flowstate/setup.md`).
- Sideloadly error "Fake2 Anisette is disabled after a crash": its Apple sign-in helper crashed
  once and stays off, so every install fails. Gear button → *Recover* → Yes, keep Anisette on
  *Auto*, then Start again; no Patreon or Remote Anisette is needed.
- Free signing allows three apps at once: FlowState, WHOOP and Encore fill all three. The
  limit counts every free-signed app on the phone, whichever Apple ID signed it, so a second
  Apple ID adds App ID registrations (ten a week each) but no slots; an extension appears to take
  a slot of its own. Install the plain IPA until a slot is free (WHOOP removed once FlowState
  replaces it), then the `-controls` IPA over it.
- Candidate IPAs go to `../final-ipas/music-app/testing/` and are staged in Downloads\IPAs
  (its README owns promotion and staging).

## Install and test

1. Install `MusicApp-…ipa` from Downloads\IPAs with IPA Installer (it installs a staged build
   by itself), and say when it is installed so that copy is cleared.
2. Open Encore, sign in on the page with the spare Google account.
3. Run the open checks in `todo.md`. Tests and log is in Settings → About & diagnostics
   (directly in Settings through build 185). Each panel section names its passing condition.
4. Report the counters (and the log, if something failed); no screenshot of account details.

**Core checks** (repeat on the new build and after changes to iOS, page scripts, audio or
lock-screen code):

1. **No ads:** about 30 songs across playlists and radios; *Ads that still started* stays at 0,
   or each ended muted and skipped.
2. **Plays while locked:** 30+ minutes locked, with song changes and other apps; *Longest
   unbroken background play* passes 30 min; unplugging headphones pauses and stays paused.
3. **Lock-screen buttons:** play/pause, next, previous and scrubbing from the lock screen,
   Control Center and the Watch's Now Playing, with artwork; next skips exactly one song.
4. **Sign-in:** still signed in after closing and reopening the app.

## Recognize and play (Shortcut)

A Shortcut that names the song playing around you, then plays it in Encore. Recognition is
Apple's (Shazam), run by Shortcuts, not the app; the app only gets the title and artist.

1. Shortcuts → + → **Recognize Music** (Shazam). In its options, turn off *Show When Run* if you
   do not want the listening sheet.
2. **If** → *Shazam Media* → *has any value*; in the Otherwise branch, **Show Notification**
   "No match" and **Stop This Shortcut**.
3. Inside the If: **Get Details of Shazam Media** → *Title*, then a second one → *Artist*.
4. **Text**: *Title* *Artist* (a space between).
5. Encore → **Search and Play**, with *Song* set to that Text.
6. Name it "What's playing" and, if you like, put it on the Action button, the lock screen
   (Shortcuts widget or Control Center → Shortcut) or say "Hey Siri, what's playing".

It needs a connection and microphone access for Shortcuts (asked the first time). Search and
play takes YouTube Music's top song for the text, so a cover or live version can come first.

## Android

Current: 0.3.0 (code 3), from `24c7c3b`, SHA-256 `e8dbc065…9d9735`, sent to Akshat; it installs over
any earlier one. The [emulator run](https://github.com/akshatksingh18/music-app/actions/runs/53169277916) opened every page
and menu and played made-up downloads one after another, with the display off and in flight mode. No YouTube song has
played yet: YouTube asks the runner's address to prove it is not a bot, so that needs the phone.

- Package `com.akshat.encore`, Android 8 or newer, version in `android/app/build.gradle.kts`; every
  APK for the phone gets a higher `versionCode`. Work happens on the `android/first` branch.
- `.github/workflows/android.yml` runs the unit tests, builds the release APK and opens its pages
  in four emulators, as a new app, with a made-up library, and through its menus and its pages (screenshots kept three days). The unsigned APK is kept seven days, encrypted to
  `android/certificate.pem`, because anyone signed in to GitHub can fetch a public repository's artifacts.
- The key is `local/android/key.pem`, in the local-only vault; a lost key means uninstalling. To make
  the APK: `gh run download <run> -n encore-android -D local/android`, then
  `openssl cms -decrypt -binary -inform DER -in local/android/encore.apk.cms -inkey local/android/key.pem -out local/android/unsigned.apk`,
  then `python scripts/sign-apk.py sign local/android/key.pem android/certificate.pem local/android/unsigned.apk <out>.apk`.
- On the phone: copy the APK over, open it from Files, allow that app to install unknown apps, then
  set Encore's battery use to Unrestricted. Never share the APK.
