# Architecture

## How it works

```
┌──────────── Music App (SwiftUI) ─────────────────────────────┐
│ Own screens: Home, Search, Library tabs, mini and full player,│
│   queue, settings (Settings → Tests keeps the phase 0 panel)  │
│     ▲ state: track, position, playing, ad, repeat, signed in  │
│     │ events: ad data removed, ad detected, up-next started   │
│     │ API answers (browse, search, next) as JSON text         │
│     │                │ commands: play, pause, next, play(id), │
│     │                │ set up-next, API request               │
│ ┌── WKWebView: music.youtube.com (Google's own player) ─────┐ │
│ │ blocklist.json  ad and ad-tracking requests blocked       │ │
│ │ core.js         message channel to Swift                  │ │
│ │ adprune.js      ad entries removed from player responses  │ │
│ │ background.js   page always "visible"; resumes system     │ │
│ │                 pauses and mutes while in the background  │ │
│ │ api.js          InnerTube requests with the page session; │ │
│ │                 starts songs and lists; the app's up-next │ │
│ │ bridge.js       state out, commands in                    │ │
│ │ adskip.js       last resort: an ad that plays is muted,   │ │
│ │                 skipped or run to its end                 │ │
│ │ datasaver.js    lowest video quality unless shown         │ │
│ │ video.js        player Video view: only the video shows   │ │
│ │ offline.js      copies the audio pieces (Downloads)       │ │
│ └───────────────────────────────────────────────────────────┘ │
│ Hidden second WKWebView (same sign-in): downloads, with       │
│   download.js playing each queued song muted and fast        │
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
  undone (`background.js`; away once the app leaves the front, a pause up to 3 s
  before is undone too, and back in front `AwayResume` plays music that stopped as it left); a silent native loop keeps the app itself running (`KeepAlive`),
  from first play until ten minutes after the last; a watchdog asks a
  quiet page for its state, presses play after six seconds of an unwanted pause (three times at
  most), and after three unanswered pings, or when iOS ends the page's process, reopens the last
  song page and seeks back (`BackgroundWatchdog`, `RestorePoint`).
- **The app's audio session mixes with others** (`.playback` with `.mixWithOthers`). WebKit
  plays the page in its own process with its own session; on iOS 27 a non-mixable app session
  starting the silent loop interrupts it, and WebKit pauses each song about two seconds in. A mixable
  app cannot be iOS's Now Playing app, so the lock screen shows WebKit's controls for the page,
  which `bridge.js` already handles (up-next, one press per action); the app's own
  `NowPlayingCenter` stays as the Tests comparison. While a saved song plays (page paused), the
  session stops mixing so iOS shows that song, and the app's `NowPlayingCenter` takes the
  lock-screen buttons; playing anything in the page makes it mixable again.
- **Akshat's pauses win.** `PlaybackIntent` turns off only on an explicit pause: his tap with
  data loaded, a lock-screen or AirPods pause, headphones or a speaker disconnecting, or a call
  that ends without "resume". Any time the page plays turns it back on. `ReconnectResume`
  plays again when headphones, Bluetooth or the car return within the keep-alive grace.
- **One press, one action.** WebKit publishes its own lock-screen controls for the page's Media
  Session as well as the app's; `bridge.js` drops a second press of the same group (play/pause,
  next, previous, seek) within 800 ms, so next never skips two songs.
- **If this still fails,** next are Picture in Picture, then native stream playback (Spotless).

## Phase 1: native screens

- **The page stays, out of sight.** The web view sits in the window behind the tabs (never
  removed, so playback and background play are unchanged); Settings brings it to the front for
  signing in, with a Done bar.
- **Catalogue through the page's own session.** `api.js` calls YouTube Music's InnerTube API
  (`/youtubei/v1/browse|search|next`) from inside the page with its cookies, the `SAPISIDHASH`
  header and the page's own client context (`ytcfg`), so results are the signed-in account's.
  Only those three endpoints, and only on music.youtube.com. Swift receives the JSON text and
  `MusicCore`'s `CatalogParser` turns it into shelves, items, search groups, the queue and moods
  off the main thread. The parser approach and search filter params follow Kaset
  (`sozercan/kaset`, MIT), written fresh; fixture tests pin the response shapes.
- **Starting playback** dispatches the page's own `yt-navigate` event with a watch endpoint
  (song plus its radio, or a list); if the address has not changed after 2.5 s it loads
  `/watch?v=…&list=…` instead.
- **The app's own up-next.** "Play next", "Add to queue" and lists from the phone (liked songs,
  history, local playlists, shelves) are kept in Swift (`UpNext`); the first one is handed to the
  page, which swaps it in during the last 0.8 s of a song or on a next press (app, lock screen or
  WebKit's control). After the app's songs, the page's own queue (radio, album) carries on.
- **Library on the phone.** Likes, local playlists, 90 days of history (up to 5,000 plays),
  recent searches and most-played artists are one JSON file in Application Support
  (`LibraryStore`); nothing is sent to the account. Saved playlists and albums of the signed-in
  account are read from the account and shown beside them.
- **Pages and extras:** album and playlist pages (`MPREb_…`/`VL…` browse,
  `CatalogParser.collection`), artist pages (`UC…`, `CatalogParser.artist`), lyrics (the `next`
  response's Lyrics tab `MPLYt…`, then its browse page), and suggestions
  (`music/get_search_suggestions`, the fourth endpoint `api.js` allows). Every song now carries
  its artist and album page IDs when YouTube Music links them; the app loads the page's `next`
  response for each new song so the player's menu and lyrics have them, and copies the links into
  the phone library. Stats and Made for you are computed on the phone from history
  (`ListeningStats`, `Mixes`); each tab keeps a navigation path in `AppScreens`, so any menu
  can open a page.
- **LRCLIB, the one request outside YouTube Music** (approved by Akshat for synced lyrics):
  `LRCLIBClient` asks `lrclib.net/api/get` (title, artist, album, length), then `/api/search`,
  over an ephemeral session with no cookies; `MusicCore`'s `LRCLIB` builds the requests, cleans
  video titles and picks the best match (timed first, length within 4 s), and `SyncedLyrics`
  reads LRC. The Settings switch (`syncedLyrics`, on by default) turns it off.
- **Spotify import** reads the export files on the phone (`SpotifyExport`), then runs
  one YouTube Music songs search per song through the page (no Spotify request), a quarter
  second apart, in a `MusicService` task that outlives the import screen.
- **Lyrics fill:** `SyncedLyrics.progress(ofLine:at:)` gives how much of the current
  line is sung, from enhanced-LRC word stamps when present, else spread over 90% of the gap to
  the next line (at most 0.09 s per character, at least 2.5 s); the view colours that many
  characters, refreshing ten times a second.
- **Siri, Shortcuts and quick actions:** App Intents in the app target itself (no extension
  needed, so nothing extra for the free Apple ID to sign). One shared `AppModel` owns the
  player, library, music service and screen state, so an intent or a quick action that arrives
  before the window acts on the same objects; music-starting actions open the app and wait in
  `MusicService.waitUntilReady()` for the page (loaded plus 1.5 s, 25 s at most). Shortcuts'
  playlist lists read the saved `library.json` directly so they never start the player. Quick
  actions arrive through an `AppDelegate` (cold launch) and a scene delegate (running).
- **Library backup:** `LibraryBackup` (MusicCore) writes the library as versioned JSON
  with ISO 8601 dates and reads either a backup or the app's own `library.json`;
  `LocalLibrary.merge` adds a backup without removing anything (likes appended, playlists by id
  with the newer edit winning, plays combined within the usual limits).
- **Hidden songs and artists** (`LocalLibrary+Hidden`): `trackStarted` presses next when
  `isBlocked` (song, or artist by page or credited name) unless Akshat chose it (`playAnyway`);
  lists from the phone pass through `playable`.
- **Library file compatibility:** `LocalLibrary` and `LocalPlaylist` decode every field with a
  default, so adding a field never makes the saved `library.json` unreadable; restore therefore
  checks for the library's own keys before accepting a bare file.
- **Automatic backup:** `AutoBackup` keeps the chosen folder as a security-scoped
  bookmark and, at most once in 20 hours, writes `Music App library.json` there through
  `NSFileCoordinator` when the app goes to the background.
- **Discovery:** playlist suggestions are `next` requests with the seed song's radio
  (`RDAMVM<videoId>`), one per seed, merged by `PlaylistSuggestions`; new releases come from the
  followed artists' pages (`browse`, at most 15, one at a time, cached six hours) filtered by
  the year in each album card's subtitle (`Releases`). Both use endpoints `api.js` already
  allows. A sleep-timer fade was dropped: iOS keeps a web page's media volume fixed at 1.
- **Playback flow:** a list from the phone is a "phone list" in `UpNext` (it keeps
  the full list and the songs already played), so Previous steps back inside it, Shuffle
  shuffles what is left and Repeat all refills it at its end; other lists leave Previous,
  Shuffle and Repeat to the page. A play is recorded once per start after `ListenRule`
  (30 s, or half a short song), and every 10 s and on pause the position is saved as a
  `ResumePoint` (UserDefaults) for Resume. Lists that are played are noted as recent lists
  for Jump back in; saved albums and playlists are `LocalLibrary.saved`.
- **Artwork and connection:** `ArtworkLoader` replaces `AsyncImage` (no cache): an
  `NSCache` of images downsampled to the shown size (60 MB) over a URL cache (200 MB on
  disk), no cookies, one request per URL at a time. `PlayerController` watches the
  connection (`NWPathMonitor`) and reloads the page when it returns after a load error.
- **Saving songs:** `offline.js`, installed on the download page and, while Also keep songs
  played to the end is on, on the main page, wraps
  `addSourceBuffer` to note each buffer's MIME type, and `appendBuffer` to copy audio buffers'
  pieces (base64, tagged with the song, buffer and piece number) to Swift before passing them
  on; no ad pieces. iPhone exposes only `ManagedMediaSource` and `ManagedSourceBuffer`, whose
  methods live on parent classes the page cannot name, so each method is wrapped once on the
  prototype that defines it. `OfflineTest` appends the pieces to one file per buffer in
  Application Support (not backed up, newest six kept), and `OfflineTake` (MusicCore) judges
  whether it is the whole song (one header, no lost pieces, no jumps, reached the end).
- **WebM to CAF:** on iPhone the page receives WebM with Opus audio, which iOS decodes but cannot
  play from a WebM file. `OpusRepackager` (MusicCore) reads the WebM (containers read in place,
  so unknown sizes and a cut-off last piece are fine; repeated clusters kept once; all lacing
  kinds) and writes the Opus packets unchanged into CAF (`desc`, `pakt` with the OpusHead
  pre-skip as priming, `data`). AVFoundation then says whether the CAF plays. CI's macOS job
  runs `scripts/check-opus.swift`, so Apple's own decoder plays a synthetic fixture
  (`scripts/make-opus-fixture.py`) before each build.
- **Downloading:** Download on a song, album, playlist or Liked songs queues its songs not on
  the phone (`MusicService+Downloads`; an album's tracks get its name and artwork).
  `Downloader` runs the queue (`DownloadQueue`, saved with the current song first) on a hidden
  second `WKWebView` with the same sign-in, 320×240 behind the main page (WebKit may pause muted
  video it thinks invisible), with the main page's scripts, `offline.js` and `download.js`
  (`downloader: true`); the first song opens `watch?v=`, later ones use the page's `play`.
  `download.js` mutes, asks for 16× (stepping down to 8, 4, 2, 1 when reset), re-presses play
  and reports the end. Its own `OfflineTest` (`DownloadTakes/`) joins the pieces; a kept song
  goes to Downloads, a failed take is tried once more, then listed as failed. The queue moves
  only in front, online, started, not in offline mode, not on an expensive path unless allowed,
  and with 1 GB free; otherwise the song goes back to the front. It retries after 45 s without
  progress and empties the page to `about:blank` when done.
  Each download is a play on the spare account. A downloaded phone list records its songs
  (`DownloadedLists`); each library save downloads songs added since. Smart downloads keep On
  repeat the same way (`Mixes.onRepeatListId`, recomputed from history). A
  download's lyrics (`songLyrics`) are saved beside it as JSON and read first, for offline.
- **Offline mode:** `canStream` is false, so `MusicService.start` plays downloads from their
  files, and `PlayerController.play` refuses the page (a downloaded song plays from its file).
- **Data saver:** `datasaver.js` asks YouTube's player for `tiny` quality on each song, if it
  offers the calls; the first try logs whether it does. The Video view moves the web view into
  the player's artwork square (given back before the square leaves the window); `video.js`
  shows only the video at `large` quality while it is on and the app is in front.
- **Downloads:** a whole song whose CAF plays and is about as long as the song goes from
  `OfflineTest` to `Downloads` (file moved to Application Support `Downloads/`, not backed up,
  with a copy of the artwork the page named; WebM copy deleted). Songs already downloaded are
  not copied again. `OfflineLibrary` (MusicCore) keeps the list; downloads asked for stay until
  removed, and only songs kept from playing count toward the limit, which deletes those not
  liked first, least recently played first, never the song playing.
- **Saved playback:** `SavedPlayer` plays one file with `AVPlayer` and reports a
  `PlaybackState` (the address names the song), so the screens, history, stats, Resume and the
  lock screen work unchanged (`PlayerController+Saved.swift`). While it is active the page is
  paused with its own pause command (which also stops its background resume), the keep-alive
  and watchdog stand down, and every command goes to it; a page report of playing more than
  4 s in hands back to the page. `MusicService.start` picks the source per song: the file when
  Downloads is the list playing or songs cannot stream (offline or the page failed to load),
  else the page. A saved song's end or Next asks `MusicService` for the next of the queue or
  list (offline, the next downloaded one).
- **Controls:** the `MusicControls` WidgetKit extension offers four `ControlWidget`
  buttons. Their actions (`Shared/RemoteIntents.swift`) are `AudioPlaybackIntent`s compiled
  into both targets, so iOS runs them in the app's process; the extension's copy is built with
  `MUSIC_CONTROLS` and does nothing. CI ad-hoc signs both, then packages the app with the
  extension (`-controls.ipa`) and a copy without `PlugIns/`.
- **Look:** dark, one teal accent (#14A38B), shelves on Home and a big-artwork player (mockup
  picks A, A, teal, dark from `mockups/phase1.html`).

## Decisions

- **YouTube Music's own web player, not stream extraction.** Google's page handles the stream
  signatures, PO tokens and SABR, the part that breaks extraction clients such as Spotless every
  few weeks. What can break here is smaller: the ad scripts and page selectors.
- **Brave's method, extended.** Brave on iOS (a WKWebView browser) blocks ads with content rules
  and scripts, and its `MediaBackgroundingScript.js` makes the page look visible and resumes pauses. This app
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
- **Built with the newest Xcode for the phone's iOS** (Xcode 27.2 for iOS 27), with the web view
  in a plain UIKit container and swipe-back gestures off: an Xcode 26.6 build crashed inside
  UIKit's touch delivery on the first tap on iOS 27.
- **Wrapped functions keep their native `toString`**, so the page cannot tell a wrapper by its
  source text.
- **Reference:** Kaset (`sozercan/kaset`, MIT) is a macOS YouTube Music client with the same
  hidden-web-player design; the phase 1 parser approach and search params are credited to it.

## Rejected

- **Spotless or a fork of it:** native stream extraction; a fork inherits its weekly fixes but
  needs Rust, ffmpeg and a heavier macOS build, and the UI is someone else's.
- **Home server with yt-dlp and a Subsonic app:** needs an always-on home machine and stores
  copies of songs.
- **Modified YouTube Music IPAs:** Google's binary repackaged by strangers.

## Code map

| Path | Job |
|---|---|
| `MusicApp/App/MusicApp.swift` | App entry: puts `AppModel`'s objects into the environment; dark, teal tint |
| `MusicApp/App/AppModel.swift` | The one shared player, library, music service and screen state |
| `MusicApp/App/MusicIntents.swift` | Siri and Shortcuts actions, the playlist entity and the Siri phrases |
| `MusicApp/App/QuickActions.swift` | The icon's quick actions and the app and scene delegates that receive them |
| `MusicApp/App/RootView.swift` | Tabs (Home, Search, Library) with the mini player, the page behind them, player and settings sheets |
| `MusicApp/App/TestPanel.swift` | The four phase 0 checks, counters, options and the on-phone log (Settings → Tests and log) |
| `MusicApp/Catalog/MusicService.swift` | Catalogue requests through the page and parsing; `+Playing` (what to play and from where, Siri, sleep timer, the app's up-next), `+Discovery` (suggestions, releases, Spotify import), `+Downloads` (a list's songs to download, its download state) |
| `MusicApp/Catalog/LibraryStore.swift` | Saves the phone library (`LocalLibrary`) as JSON |
| `MusicApp/Catalog/AutoBackup.swift` | The daily library copy in a chosen folder (bookmark, coordinated write) |
| `MusicApp/Catalog/ArtworkLoader.swift` | Cached, downsampled artwork loading for every cover |
| `MusicApp/Catalog/LRCLIBClient.swift` | The LRCLIB lyrics request (no cookies), behind the Settings switch |
| `MusicApp/Screens/` | Components (screen state and routes, artwork, rows, cards, item menu), Home (recently played, made for you), Search (suggestions, moods, artist songs), Library (local playlists; the History page is hidden), DetailViews (album/playlist and artist pages), Stats (Your week), Player (sleep timer, double-tap like) and mini player, CarMode, Lyrics (timed fill, full screen, per-song timing), Spotify import, Queue, Settings (library backup, automatic backup, Offline), SeeAll (a shelf in full), Downloads, DownloadControls (Download button, row marks, Downloading section), hidden songs, playlist covers |
| `MusicApp/Player/PlayerController.swift` | Owns the web view, connection, keep-alive, watchdog and commands; `+Page` (scripts, rules, page messages), `+Audio` (lock screen, audio session), `+Saved` (playing downloads), `+Video` (the Video view, `PageHost`) |
| `MusicApp/Player/OfflineTest.swift` | Saving songs: joins the page's audio pieces into files, repackages and checks them, hands whole songs to Downloads (Tests shows each try) |
| `MusicApp/Player/Downloads.swift` | The downloaded songs: files, artwork copies, storage limit, removal |
| `MusicApp/Player/Downloader.swift` | The download queue and its hidden page: starts, watches, retries and hands over each song |
| `MusicApp/Player/SavedPlayer.swift` | Plays one downloaded file with `AVPlayer`, reporting the page's `PlaybackState` |
| `Shared/RemoteIntents.swift` | Play/pause, next, previous and like actions for Siri, Shortcuts and the controls |
| `MusicControls/MusicControls.swift` | The Control Center and lock-screen controls |
| `MusicApp/Player/KeepAlive.swift` | The silent loop that keeps the app running |
| `MusicCore/` | Swift package of pure logic, tested on Linux: `PlaybackIntent`, `KeepAlivePolicy`, `BackgroundWatchdog`, `BackgroundRun`, `RestorePoint`, `SilentAudio`, `AwayResume`; `Catalog` and `CatalogParser` (every YouTube Music response the app reads, `ShelfLink`, continuations; anonymous fixtures in `Tests/…/Fixtures`); `LocalLibrary` and `UpNext`; `ListeningStats` and `Mixes`; `SyncedLyrics` (LRC, word stamps, line fill) and `LRCLIB` (requests and matching); `WeeklyRecap`; `SpotifyExport` (export files and song matching); `LibraryBackup` and `LocalLibrary.merge`; `Releases` and `PlaylistSuggestions`; `ListenRule`, phone-list Previous/Shuffle/Repeat in `UpNext`, saved and recent lists, library search; `OfflineTake` and `MediaContainer`; `OfflineLibrary` (downloads, deletions over the limit), `DownloadedLists` (downloaded phone lists), `DownloadQueue`, `LibraryChange`, `LyricsShare`, `ReconnectResume`, `SleepCountdown`, `PlayCount`, `LikedMixes`, `SpreadShuffle`, `ListTools`, `LongPlaces`, `ListProgress`, `MonthSummary`, `YearSummary`; `OpusRepackager` (WebM/Opus to CAF; synthetic fixture `opus-silence.webm`) |
| `MusicApp/Player/WebEventProxy.swift` | WebKit delegate and message handler, forwarded as closures |
| `MusicApp/Player/WebViewContainer.swift` | Puts the web view into SwiftUI inside a plain UIKit container |
| `MusicApp/Player/CrashRecorder.swift` | Writes iOS's crash reports (MetricKit) from the last run into the Tests log |
| `MusicApp/Player/NowPlayingCenter.swift` | Lock-screen info, artwork and remote commands |
| `MusicApp/Player/TestRecords.swift` | Playback state (with the song's ID and list), today's ad tally, test counters, options and the event log |
| `Web/*.js`, `Web/blocklist.json` | Page scripts and request rules (above) |
