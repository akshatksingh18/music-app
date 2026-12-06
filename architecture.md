# Architecture

## How it works

```
┌──────────── Music App (SwiftUI) ─────────────────────────────┐
│ Phase 0: a header with Tests, then the YouTube Music page     │
│ Phase 1: own screens (home, search, player, queue, library)   │
│     ▲ state: track, position, playing, ad showing             │
│     │ events: ad data removed, ad detected, resumes           │
│     │                         │ commands: play, pause, next…  │
│ ┌── WKWebView: music.youtube.com (Google's own player) ─────┐ │
│ │ blocklist.json  ad and ad-tracking requests blocked       │ │
│ │ core.js         message channel to Swift                  │ │
│ │ adprune.js      ad entries removed from player responses  │ │
│ │ background.js   page always "visible"; resumes system     │ │
│ │                 pauses and mutes while in the background  │ │
│ │ bridge.js       state out, commands in                    │ │
│ │ adskip.js       last resort: an ad that plays is muted,   │ │
│ │                 skipped or run to its end                 │ │
│ └───────────────────────────────────────────────────────────┘ │
│ Lock screen: MPNowPlayingInfoCenter + MPRemoteCommandCenter  │
│ AVAudioSession .playback + UIBackgroundModes audio           │
│ Keep-alive: silent AVAudioPlayer loop while music is wanted  │
│ Watchdog (every 5 s in the background): ping, press play,    │
│   or reopen the last song page at its position               │
└──────────────────────────────────────────────────────────────┘
```

## Background playback

- **Sideloading is not the limit.** Background audio is the `UIBackgroundModes` `audio`
  Info.plist key, not an entitlement, and a free Apple ID's profile allows Background Modes;
  CI's `check-app.py` confirms the key in every build.
- **The real risk is WebKit's process.** The music plays in WebKit's own web-content and media
  processes, which iOS can suspend in the background, most often between songs; standalone web
  apps (PWAs) are known for it. Akshat's Brave, also a WKWebView app, keeps playing, so the
  method works on his phone; the layers below add margin.
- **Layers, from the page out:** the page always looks visible and its own pauses and mutes are
  undone (`background.js`); a silent native loop keeps the app itself running and the Now
  Playing app (`KeepAlive`), from first play until ten minutes after the last; a watchdog asks a
  quiet page for its state, presses play after six seconds of an unwanted pause (three times at
  most), and after three unanswered pings, or when iOS ends the page's process, reopens the last
  song page and seeks back (`BackgroundWatchdog`, `RestorePoint`).
- **Akshat's pauses win.** `PlaybackIntent` turns off only on an explicit pause: his tap with
  data loaded, a lock-screen or AirPods pause, headphones or a speaker disconnecting, or a call
  that ends without "resume". Any time the page plays turns it back on.
- **One press, one action.** WebKit publishes its own lock-screen controls for the page's Media
  Session as well as the app's; `bridge.js` drops a second press of the same group (play/pause,
  next, previous, seek) within 800 ms, so next never skips two songs.
- **If this still fails on the phone,** the next options are Picture in Picture for the video
  element, then native playback of streams (the Spotless route), in that order.

## Decisions

- **YouTube Music's own web player, not stream extraction.** Google's page handles the stream
  signatures, PO tokens and SABR, the part that breaks extraction clients such as Spotless every
  few weeks. What can break here is smaller: the ad scripts and page selectors.
- **Brave's method, extended.** Brave on iOS is a WKWebView browser: content-blocker rules plus
  injected scripts for ads, and a background script that makes the page look visible and resumes
  pauses the page did not ask for (`MediaBackgroundingScript.js` in `brave/brave-core`). Akshat's
  Brave keeps YouTube Music playing on a locked phone, so the method works for him. This app
  serves one site, so it can go further: it hides every visibility signal, swallows the events,
  undoes unasked-for mutes, and knows the real background state from Swift.
- **Ads in four layers**, each a fallback for the one before: block ad requests, prune
  `adPlacements`, `playerAds` and `adSlots` from player responses (`JSON.parse`,
  `Response.json`, XHR JSON, `ytInitialPlayerResponse`), detect an ad that still plays
  (`ad-showing` / `ad-interrupting` on the player), then mute it, press skip or seek to its end.
  Ads stitched into the content stream would defeat the first two layers, as they would Brave.
- **Own lock-screen controls.** WebKit's automatic Now Playing inside an app is unreliable, so
  the app publishes `MPNowPlayingInfoCenter` itself and sends lock-screen presses to the page.
  Phase 0 keeps a toggle to compare against WebKit's own.
- **Commands go through YouTube's own Media Session handlers** (captured by wrapping
  `setActionHandler`, as Kaset does), with player-bar buttons and the media element as fallbacks.
- **Safari's user agent suffix** (`Version/26.0 Mobile/15E148 Safari/604.1`), so Google treats the
  view as Safari for sign-in and serves the same mobile site Brave gets.
- **Spare Google account, data on the phone.** YouTube's recommendations come from a spare
  account; likes, playlists, history and stats the app adds (phase 1+) stay on the phone.
- **Wrapped functions keep their native `toString`**, so the page cannot tell a wrapper by its
  source text.
- **Reference:** Kaset (`sozercan/kaset`, MIT) is a macOS YouTube Music client with the same
  hidden-web-player design; its data parsers and bridge are a source for phase 1, with credit.

## Rejected

- **Spotless or a fork of it:** native stream extraction; a fork inherits its weekly fixes but
  needs Rust, ffmpeg and a heavier macOS build, and the UI is someone else's.
- **Home server with yt-dlp and a Subsonic app:** needs an always-on home machine and stores
  copies of songs.
- **Modified YouTube Music IPAs:** Google's binary repackaged by strangers.

## Code map

| Path | Job |
|---|---|
| `MusicApp/App/MusicApp.swift` | App entry; passes scene phase to the player |
| `MusicApp/App/RootView.swift` | Phase 0 screen: header and the page |
| `MusicApp/App/TestPanel.swift` | The four checks, counters, options and the on-phone log |
| `MusicApp/Player/PlayerController.swift` | Owns the web view, scripts, audio session, keep-alive, watchdog, lock screen and counters |
| `MusicApp/Player/KeepAlive.swift` | The silent loop that keeps the app running |
| `MusicCore/` | Swift package of pure logic, tested on Linux: `PlaybackIntent`, `KeepAlivePolicy`, `BackgroundWatchdog`, `BackgroundRun`, `RestorePoint`, `SilentAudio` |
| `MusicApp/Player/WebEventProxy.swift` | WebKit delegate and message handler, forwarded as closures |
| `MusicApp/Player/WebViewContainer.swift` | Puts the web view into SwiftUI inside a plain UIKit container |
| `MusicApp/Player/CrashRecorder.swift` | Writes iOS's crash reports (MetricKit) from the last run into the Tests log |
| `MusicApp/Player/NowPlayingCenter.swift` | Lock-screen info, artwork and remote commands |
| `MusicApp/Player/TestRecords.swift` | Playback state, test counters, options and the event log |
| `Web/*.js`, `Web/blocklist.json` | Page scripts and request rules (above) |
