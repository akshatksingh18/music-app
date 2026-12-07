# Setup

Current: build 7 (0.7.0: build 6 plus time-synced lyrics from LRCLIB) from `96afb08`, run
`47729460018`, release `build-7`, Xcode 27.2; SHA-256
`65f4baf835d2c3b3ac8823b911493901d1797cef641d173d693ff1d41e30e311`, dSYM UUID
`AAF9989A-BDCD-31F9-9DCC-3816F109A9E9`, in `../final-ipas/music-app/testing/` and staged in
Downloads; CI checks (37 MusicCore tests, 24 page-script tests) and the downloaded checksums
pass; not installed yet. Install it over build 4 with Sideloadly; sign-in should carry over
(same bundle ID). Builds 5 (0.5.0, phase 1 screens, `0ad0eaa`, SHA-256 `d46711da…eb67`) and 6
(0.6.0, pages, lyrics, stats, `48e3649`, SHA-256 `a0955945…cfdb`) were never installed; build 7
replaces them. Build 4 (0.4.0, `45440b5`, SHA-256 `431ab589…025a`) was installed on
iOS 27.2.1: taps worked, the spare Google account signed in and music played; the four phase 0
checks were not reported. Build 3 crashed on the first tap inside UIKit's touch delivery
(`-[UIGestureRecognizer _delayTouchesForEvent:inPhase:]`, Xcode 26.6 build on iOS 27); build 4
fixed it with Xcode 27.2, swipe-back gestures off and the web view in a plain UIKit container.
Build 2 broke the page at start-up (its `play` and `setActionHandler` wrappers called
themselves). Earlier hashes: build 1 `bbf7ce73…0e48`, build 2 `3de8a469…25c1`, build 3
`f846f48c…04a3`.

## Identity

- Display name `Music App`. Source bundle ID `com.akshat.personal.musicapp`; the signer may add a
  team suffix. Record the final signed ID only in local, untracked notes.
- Version and build: `project.yml`. Every new IPA gets a new build number.

## Toolchain and CI

- No local Mac. Windows for editing; GitHub Actions for builds. `.github/workflows/ios.yml` runs
  on every push except docs-only ones, on pull requests and on demand:
  - Linux: actionlint, `node --check` on every page script, `node --test tests/web.test.mjs`
    (the runner's Node), `swift test --package-path MusicCore` (the runner's Swift).
  - The `xcode-27` image, Xcode 27.2 (the phone runs iOS 27; build 3, built with Xcode 26.6,
    crashed inside UIKit on the first tap) and XcodeGen 2.46.0, pinned in the workflow (its
    label is declared in `.github/actionlint.yaml`): generate the project,
    build the Release device app unsigned, ad-hoc sign it without entitlements, check bundle and
    IPA with `scripts/check-app.py`, and on pushes to `main` publish IPA, dSYM zip (to read
    MusicApp's frames in a crash report), `SHA256SUMS` and `build-info.txt` (with the dSYM UUID) as the private prerelease `build-<build number>` (a rerun replaces its
    files). Not an Actions artifact: the account's artifact storage quota is shared with the
    other private repositories and was full. Download with
    `gh release download build-<n> --repo akshatksingh18/music-app`.
- `origin` is the private `akshatksingh18/music-app`. Private macOS minutes count ten times
  against the free monthly allowance; a build takes a few minutes, so avoid pushes that only
  trigger rebuilds. Commits use the GitHub noreply address, set in this repo's local Git config.
- Locally only the page-script tests run (`node --test tests/web.test.mjs`).

## Signing and install

- Free Apple Personal Team; no entitlements are needed, so Sideloadly and Impactor both work.
- **Signer: Sideloadly**, with its automatic refresh, the setup WHOOP already uses (daemon at
  Windows sign-in, Wi-Fi sync; `../whoop/build/research-local/audit-3200c154-source/guides/IOS_SIDELOAD.md`).
  A music app is used daily, and a lapsed seven-day signature means no music, so the refresh
  that already works for WHOOP wins over Impactor's manual re-sign; Impactor stays only for
  FlowState, which needs it for HealthKit. Default automatic bundle ID; record the final signed
  ID only in local, untracked notes. Fallback: Impactor (`../flowstate/setup.md`).
- Free signing allows three apps at once: FlowState, WHOOP and Music App fill all three.
- Candidate IPAs go to `../final-ipas/music-app/testing/` and are staged in Downloads (its
  README owns promotion and staging).

## Phase 0 test procedure

1. Install `MusicApp-…ipa` from Downloads with Sideloadly (same Apple ID as WHOOP), keep
   automatic refresh on, and say when it is installed so the Downloads copy is cleared.
2. Open Music App, sign in on the page with the spare Google account.
3. Open **Tests** and run the four checks in `todo.md`; each section of the panel names its
   passing condition.
4. Report the counters (and the log, if something failed); no screenshot of account details.
