# Setup

Current: build 13 (0.13.0) from `2d03585`, release `build-13`, in
`../final-ipas/music-app/testing/`: `MusicApp-0.13.0-13-2d0358578c7d.ipa` (SHA-256 `7c055873…b127`,
staged in Downloads) and `…-controls.ipa` (`50e3563f…01cf`), dSYM UUID
`57036FB3-9D72-3FEB-A2D9-45E2D387B8FF`; CI checks and the downloaded checksums pass. Installed
over build 4; songs paused two seconds in until *Silent keep-alive audio* was turned off (fixed
in the next build). On the phone so far (iOS 27): the page loads, the spare account signs in,
music plays.

## Identity

- Display name `Music App`. Source bundle ID `com.akshat.personal.musicapp`; the signer may add a
  team suffix. Record the final signed ID only in local, untracked notes.
- Version and build: `project.yml`. Every new IPA gets a new build number.

## Toolchain and CI

- No local Mac. Windows for editing; GitHub Actions for builds. `.github/workflows/ios.yml` runs
  on every push except docs-only ones, on pull requests and on demand:
  - Linux: actionlint, `node --check` on every page script, `node --test tests/web.test.mjs`
    (the runner's Node), `swift test --package-path MusicCore` (the runner's Swift).
  - The `xcode-27` image, Xcode 27.2 (the phone runs iOS 27; see `architecture.md` → Decisions)
    and XcodeGen 2.46.0, pinned in the workflow (its
    label is declared in `.github/actionlint.yaml`): generate the project,
    build the Release device app unsigned, ad-hoc sign it and its controls extension without
    entitlements, check both IPAs (with and without the extension) with `scripts/check-app.py`,
    and on pushes to `main` publish both IPAs, dSYM zip (to read
    MusicApp's frames in a crash report), `SHA256SUMS` and `build-info.txt` (with the dSYM UUID) as the private prerelease `build-<build number>` (a rerun replaces its
    files). Not an Actions artifact: the account's artifact storage quota is shared with the
    other private repositories and was full. Download with
    `gh release download build-<n> --repo akshatksingh18/music-app`.
- `origin` is the private `akshatksingh18/music-app`. Private macOS minutes count ten times
  against the free monthly allowance; a build takes a few minutes, so avoid pushes that only
  trigger rebuilds. GitHub sometimes gives no macOS runner ("not acquired by Runner"); rerun the
  failed job (`gh run rerun <id> --failed`), which costs nothing until it starts. Commits use the GitHub noreply address, set in this repo's local Git config.
- Locally only the page-script tests run (`node --test tests/web.test.mjs`).

## Signing and install

- Free Apple Personal Team; no entitlements are needed, so Sideloadly and Impactor both work.
- **Signer: Sideloadly**, with its automatic refresh, the setup WHOOP already uses (daemon at
  Windows sign-in, Wi-Fi sync; `../whoop/build/research-local/audit-3200c154-source/guides/IOS_SIDELOAD.md`).
  A music app is used daily, and a lapsed seven-day signature means no music, so the refresh
  that already works for WHOOP wins over Impactor's manual re-sign; Impactor stays only for
  FlowState, which needs it for HealthKit. Default automatic bundle ID; record the final signed
  ID only in local, untracked notes. Fallback: Impactor (`../flowstate/setup.md`).
- Free signing allows three apps at once: FlowState, WHOOP and Music App fill all three. The
  limit counts every free-signed app on the phone, whichever Apple ID signed it, so a second
  Apple ID adds App ID registrations (ten a week each) but no slots; an extension appears to take
  a slot of its own. Install the plain IPA until a slot is free (WHOOP removed once FlowState
  replaces it), then the `-controls` IPA over it.
- Candidate IPAs go to `../final-ipas/music-app/testing/` and are staged in Downloads (its
  README owns promotion and staging).

## Install and test

1. Install `MusicApp-…ipa` from Downloads with Sideloadly (same Apple ID as WHOOP), keep
   automatic refresh on, and say when it is installed so the Downloads copy is cleared.
2. Open Music App, sign in on the page with the spare Google account.
3. Run the checks in `todo.md` (Settings → Tests and log); each panel section names its passing
   condition.
4. Report the counters (and the log, if something failed); no screenshot of account details.
