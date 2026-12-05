# Setup

Nothing installed yet. Candidate: 0.2.0 build 2 from `1bb0f89`, run `47492773271`, release
`build-2`, SHA-256 `3de8a469169dfd490bab99438f3aa560df4229353381d03eb9a22013884a25c1`, in
`../final-ipas/music-app/testing/`. CI checks (13 page-script and 8 MusicCore tests) and the
downloaded checksum pass. Build 1 (`d838983`, SHA-256 `bbf7ce73…0e48`) was never installed.

## Identity

- Display name `Music App`. Source bundle ID `com.akshat.personal.musicapp`; the signer may add a
  team suffix. Record the final signed ID only in local, untracked notes.
- Version and build: `project.yml`. Every new IPA gets a new build number.

## Toolchain and CI

- No local Mac. Windows for editing; GitHub Actions for builds. `.github/workflows/ios.yml` runs
  on every push except docs-only ones, on pull requests and on demand:
  - Linux: actionlint, `node --check` on every page script, `node --test tests/web.test.mjs`
    (the runner's Node), `swift test --package-path MusicCore` (the runner's Swift).
  - `macos-26`, Xcode 26.6 and XcodeGen 2.46.0 (pinned in the workflow): generate the project,
    build the Release device app unsigned, ad-hoc sign it without entitlements, check bundle and
    IPA with `scripts/check-app.py`, and on pushes to `main` publish IPA, `SHA256SUMS` and
    `build-info.txt` as the private prerelease `build-<build number>` (a rerun replaces its
    files). Not an Actions artifact: the account's artifact storage quota is shared with the
    other private repositories and was full. Download with
    `gh release download build-<n> --repo akshatksingh18/music-app`.
- `origin` is the private `akshatksingh18/music-app`. Private macOS minutes count ten times
  against the free monthly allowance; a build takes a few minutes, so avoid pushes that only
  trigger rebuilds. Commits use the GitHub noreply address, set in this repo's local Git config.
- Locally only the page-script tests run (`node --test tests/web.test.mjs`).

## Signing and install

- Free Apple Personal Team; no entitlements are needed, so Impactor or Sideloadly both work.
  Impactor (`../installers/impactor-2.7.3/`, setup in `../flowstate/setup.md`) is the default, so
  every app shares one signer and certificate.
- Free signing allows three apps at once: FlowState, WHOOP and Music App fill all three.
  Re-sign every seven days.
- Candidate IPAs go to `../final-ipas/music-app/testing/` (its README owns promotion).

## Phase 0 test procedure

1. Install the IPA with Impactor (Mode Install, same Apple ID as FlowState).
2. Open Music App, sign in on the page with the spare Google account.
3. Open **Tests** and run the four checks in `todo.md`; each section of the panel names its
   passing condition.
4. Report the counters (and the log, if something failed); no screenshot of account details.
