# Architecture

## How it works

```
Encore (SwiftUI)
  Own screens: Home, Search and Library tabs, mini and full player, queue, settings
    ^ state: track, position, playing, ad, repeat, signed in
    | events: ad data removed, ad detected, up-next started
    | API answers (browse, search, next) as JSON text
    |                  | commands: play, pause, next, play(id), set up-next, API request
    |                  v
  WKWebView: music.youtube.com (Google's own player) + Web/ (PageScripts: bundled or updated)
    blocklist.json  ad and ad-tracking requests blocked
    core.js         message channel to Swift
    adprune.js      ad entries removed from player responses
    background.js   page always "visible"; resumes system pauses and mutes in the background
    api.js          InnerTube requests with the page session; starts songs and lists; up-next
    bridge.js       state out, commands in
    adskip.js       last resort: an ad that plays is muted, skipped or run to its end
    datasaver.js    lowest video quality (the video never shows)
    skips.js        seeks past SponsorBlock's non-music parts
    speed.js        speed and pitch, set again per song
    offline.js      copies the audio pieces (Downloads)
    wholefile.js    download page only: fetches the page's audio address whole
    sabrtest.js     download page only: fetches the page's SABR stream whole
  Hidden second WKWebView (same sign-in): downloads; download.js plays each song muted, fast
  Lock screen: MPNowPlayingInfoCenter + MPRemoteCommandCenter
  AVAudioSession .playback + UIBackgroundModes audio
  Keep-alive: silent AVAudioPlayer loop while music is wanted
  Watchdog (every 5 s in the background): ping, press play, or reopen the last song page
```

Swift code is in `MusicApp/` (app, catalogue, screens, player); every rule that needs no iPhone
is in `MusicCore`, a package tested on Linux in CI.

## Background playback

- **Why layers:** background audio is the `UIBackgroundModes` `audio` Info.plist key, not an
  entitlement, so a free Apple ID allows it (`check-app.py` confirms it in every build). The
  risk is WebKit's processes, which iOS can suspend in the background (most often between
  songs); Akshat's Brave (also WKWebView) keeps playing, and the layers below add margin.
- **Layers, from the page out:** the page always looks visible and its own pauses and mutes
  are undone (`background.js`; a pause up to 3 s before leaving the front too; back in front,
  `AwayResume` plays music that stopped as it left); a silent native loop keeps the app
  running (`KeepAlive`) from first play until ten minutes after the last (made again, with a
  saved song, when iOS resets its audio services); a watchdog asks a quiet page for its state,
  presses play after 6 s of an unwanted pause (three times at most), and after three
  unanswered pings, or when iOS ends the page's process (at most three in five minutes:
  `PageRecovery`), reopens the last song page and seeks back (`BackgroundWatchdog`,
  `RestorePoint`).
- **The app's audio session mixes with others** (`.playback` with `.mixWithOthers`). WebKit
  plays the page in its own process and session; on iOS 27 a non-mixable app session starting
  the silent loop interrupts it (WebKit pauses each song about 2 s in). So the lock screen
  shows WebKit's controls, which `bridge.js` handles. While a saved song plays the session
  stops mixing and the app's `NowPlayingCenter` takes the lock screen.
- **Akshat's pauses win.** `PlaybackIntent` turns off only on an explicit pause: his tap with
  data loaded, a lock-screen or AirPods pause, headphones or a speaker disconnecting, or a
  call that ends without "resume". Any time the page plays turns it back on. `ReconnectResume`
  plays again when headphones, Bluetooth or the car return within the keep-alive grace; after
  a call, `InterruptionResume` resumes only what was playing.
- **One press, one action.** WebKit publishes its own lock-screen controls for the page's Media
  Session as well as the app's; `bridge.js` drops a second press of the same group (play/pause,
  next, previous, seek) within 800 ms, so next never skips two songs; the app's own seeks all
  run, so quick drags of the scrubber each land.

## The page and the catalogue

- **The page stays, out of sight.** The web view sits in the window behind the tabs (never
  removed); Settings brings it to the front for signing in.
- **Catalogue through the page's own session.** `api.js` calls YouTube Music's InnerTube API
  (`/youtubei/v1/browse|search|next`, and `music/get_search_suggestions`) from inside the page
  with its cookies, the `SAPISIDHASH` header and the page's client context (`ytcfg`), so results
  are the signed-in account's; only those four (and account sync's writes), only on
  music.youtube.com. Swift receives the JSON text and `CatalogParser` turns it into shelves,
  items, search groups, the queue and moods off the main thread; fixture tests pin the shapes. A
  shelf or row it cannot read or open (a song without its video) is skipped, never the page.
- **Starting playback** dispatches `yt-navigate` with a watch endpoint, else loads
  `/watch?v=…&list=…` after 2.5 s.
- **Pages and extras:** album and playlist pages (`MPREb_…`/`VL…` browse,
  `CatalogParser.collection`), artist pages (`UC…`, `CatalogParser.artist`), lyrics and
  Related (the `next` response's `MPLYt…` and `MPTRt…` tabs, then their browse pages; Related
  as shelves, cached per song), song credits (`MPTC…` browse, `CatalogParser.credits`) and radio tunings (`RadioTuning`, `MusicService.tune`). Each new song's
  `next` response gives its menu, lyrics, Related and links. Stats and mixes come from history
  (`ListeningStats`, `Mixes`); `AppScreens` keeps each tab's path.
- **Discovery:** playlist suggestions are `next` requests with the seed song's radio
  (`RDAMVM<videoId>`), one per seed, merged by `PlaylistSuggestions` (Discover weekly, without
  `knownSongIds`; a radio from several songs, up to four random seeds); new releases come from the followed artists' pages (`browse`, at most 15, one
  at a time, cached six hours) filtered by the year in each album card's subtitle (`Releases`).
- **Artwork and connection:** `ArtworkLoader`: an `NSCache` of downsampled images (60 MB) over
  a 200 MB disk URL cache, no cookies, one request per URL at a time. `PlayerController`
  watches the connection (`NWPathMonitor`) and reloads the page when it returns after a load
  error; a load failing online retries three times (`PageRecovery`).

## Playing

- **The app's own up-next.** "Play next", "Add to queue" and lists from the phone (liked
  songs, history, local playlists, shelves) are kept in Swift (`UpNext`); the first one is
  handed to the page, which swaps it in during a song's last 0.8 s or on any next press; then
  the page's own queue carries on. The queue is saved, sent again when the page reloads, and read
  back at launch.
- **YouTube Music's queue** is only shown until it is edited, shuffled or tuned. Then `UpNext`
  takes it over (`UpNextList.swift`, `MusicService+Queue`), as the page has no command for these
  and its Shuffle button reports no state. `PageTail` names the page list it came from, which is
  asked for more songs as it runs short. The order first shown is kept: asking again reorders it.
- **Song changes.** The page's address changes before its names. `SongChange` holds the new song
  back (`PlaybackState.settled`) until both changed, or 4 s; lyrics, plays and the resume point
  use settled songs only. The song on its way (`startingSong`) is shown meanwhile.
- **Repeat is the app's** (`PlayerController.repeatMode`): the page has no repeat button at a phone's
  width. Repeat one starts the song again just before its end (`api.js`; `SavedPlayer` for
  downloads); Repeat all takes over the page's list, as above, and `UpNext` starts it again.
- **Phone lists.** `UpNext` keeps Previous, the remaining songs for Shuffle and the original
  order for Repeat all, reshuffled each round when the list plays shuffled. Queue jumps and Resume keep the playlist ID for privacy and the saved
  file flag for offline groups. Only older queues infer file playback from the name Downloads.
  Private sessions and private playlists skip Jump back in.
  Ordered plays feed Continue (`ListProgress`).
- **What is kept while playing:** a play is recorded once per start after `ListenRule` (30 s,
  or half a short song); every 10 s and on pause the position is saved as a `ResumePoint`
  (UserDefaults) for Resume, and a long track's as a `LongPlaces` entry. A page that came back at
  that song without playing it counts as nothing playing.
- **Speed.** `applySpeed(of:)` sets each starting song's own speed (`SongSpeeds`, UserDefaults) or
  the usual one, for the page, saved songs and the lock screen alike.
- **Hidden songs and artists** (`LocalLibrary+Hidden`): `trackStarted` presses next when
  `isBlocked` (song, or artist by page or credited name) unless Akshat chose it
  (`playAnyway`); lists from the phone pass through `playable`. `MusicService.playsPrivately`
  (a private phone list's own songs, or `privateSongs`) keeps a play out of history, skips and
  scrobbles.
- **Saved playback:** `SavedPlayer` plays one downloaded file with `AVPlayer` and reports a
  `PlaybackState`, so every screen and the lock screen work unchanged (`+Saved`). While active,
  the page is paused, keep-alive and watchdog stand down and commands go to it; a page report of
  playing more than 4 s in hands back to the page. `MusicService.start` plays the file when
  Downloads is playing or songs cannot stream. Its end, Next or a file that will not play asks
  for the next; five failures in a row stop (`FailedPlays`).
- **Offline mode:** `canStream` is false: `MusicService.start` plays downloads from their
  files and `PlayerController.play` refuses the page.
- **Data saver:** `datasaver.js` asks for `tiny` quality per song; the video never shows.
- **Seeking:** the scrubber and the ±15/30 s buttons send `seek`; `bridge.js` calls the player's
  `seekTo` (the Media Session handler ignored it on the phone), 1.5 s later sets the media
  element if the song is not there (logged), and reports a landed seek at once. Until then the
  bar shows the seek's place (`SeekHold`, up to 6 s); it redraws each frame while playing.
- **Lyrics lines:** the current line lights whole (`SyncedLyrics.lineIndex(at:)`, ten checks a
  second; word-by-word filling drifted).

## Library and data safety

- **Library on the phone.** Likes, local playlists, 90 days of history (up to 5,000 plays),
  recent searches and most-played artists are one JSON file in Application Support
  (`LibraryStore`), written off the main thread, a burst of changes as one write, flushed on
  leaving the front (`LibrarySaver`); the account's saved lists show beside them, less those
  shown here.
- **File compatibility:** every field decodes with a default and every list entry by entry
  (`lossyArray`, `LossyList`), so new fields never break `library.json`. `LibraryFile` moves a
  file that fails to decode aside, and copies one with dropped entries aside (newest five
  kept), before anything saves; if that fails, nothing saves that session. A failed write
  (`LibrarySaver`) is kept for the next save or flush; `onFailure` reports it.
- **Locked at launch.** iOS can start the app before the first unlock, when saved files and
  settings read empty. Each such store (`library.json` as `.locked`, the downloads and kept
  lists, download queue, ListenBrainz, account sync, Tests switches, long-mix places and list
  progress) is read again in front and never saved over before; whatever was noted meanwhile is
  merged (`AppModel.readWhatLaunchCouldNot`, `recovered`).
- **Backup:** `LibraryBackup` writes the library as versioned JSON with ISO 8601 dates and reads
  either a backup or the app's own `library.json`; `LocalLibrary.merge` adds a backup without
  removing anything (likes appended, playlists by id, newer edit winning, plays combined within
  the usual limits). `AutoBackup` keeps the chosen folder as a security-scoped bookmark and, at
  most once in 20 hours, writes `Encore library.json` there through `NSFileCoordinator` on
  going to the background.
- **Spotify import** reads the export files on the phone (`SpotifyExport`), then searches
  YouTube Music per song through the page (no Spotify request), 0.25 s apart, in a
  `MusicService` task. History files become `LocalLibrary.spotifyMonths` (`SpotifyHistory`, off
  the main thread), added in `listeningMonths`.

## Downloads

- **Saving songs:** `offline.js` (download page; main page while Keep songs played to the end is
  on) wraps `addSourceBuffer` and `appendBuffer` to copy each audio piece (song, buffer, number;
  no ads) to Swift, on iPhone once on the unnamed parent prototype of `ManagedMediaSource` that
  defines each. `OfflineTest` joins them per buffer (Application Support, not backed up, newest
  six kept); `OfflineTake` judges a whole song (one header, no lost pieces or jumps, the end).
- **WebM to CAF:** the iPhone page gets WebM/Opus, which iOS decodes but cannot play from WebM.
  `OpusRepackager` reads the WebM (unknown sizes, cut-off pieces, every lacing) and writes the
  Opus packets unchanged into CAF (`desc`, `pakt` with the OpusHead pre-skip as priming,
  `data`); AVFoundation says whether it plays. Before each build CI's macOS job proves Apple's
  decoder plays a synthetic fixture (`scripts/check-opus.swift`).
- **The queue:** Download queues songs not on the phone (`MusicService+Downloads`). `Downloader`
  runs the saved `DownloadQueue` (songs downloading first) on a hidden second `WKWebView` (same
  sign-in; 320×568 behind the main page so WebKit runs it; smaller, it loses the song) with the
  main scripts plus `offline.js`, `download.js`, `wholefile.js` and `sabrtest.js`: the first
  song opens `watch?v=`, later ones use the page's `play`. On each song's first own audio
  request `wholefile.js` fetches it whole in 1–2 s: from the page's SABR stream (`sabrtest.js`,
  googlevideo's `SabrStream` with the page's token), else its plain address in 2 MB ranges;
  every byte must come and the length match. Meanwhile the page goes on to the next song (SABR
  only; up to three finish); a song whose fetch then fails goes back first, and the page
  stays with it. `download.js` mutes and asks for 16× (less for a song that resets it): that
  copy, done once buffered to the end, is the fallback. `OfflineTest` judges each song's fullest
  take; a failed song is retried once; page failures cost none (`PageRecovery`). It runs only in
  front, online, off expensive paths unless allowed, with 1 GB free; retries after 45 s without
  progress or if the player drops the song. A stop drops takes and page.
- **Kept songs:** a whole song whose CAF plays and is about as long as the song goes to
  `Downloads` (Application Support `Downloads/`, not backed up, with artwork (refetched if
  missing) and lyrics JSON (read first offline)). `OfflineLibrary` keeps the list, read entry by
  entry; downloads asked for stay until removed, and only songs kept from playing count toward
  the limit (unliked, least recently played first, never the song playing). On launch an entry
  without its file drops and a file no entry owns goes (`strayFiles`), but never when the list
  was not read or over three songs' audio would go. A downloaded list records its songs
  (`DownloadedLists`). Phone lists and On repeat follow library saves. Catalogue downloads
  keep ordered IDs separately (`OfflineGroup`). Album tags alone never prove completeness.
  `OfflineCheck` compares playlist IDs to saved durations and queued IDs. Filling gaps once
  leaves automatic downloads unchanged.

## Approved outside requests

Each was approved by Akshat (`CLAUDE.md` lists what each may send); nothing else leaves the
phone except YouTube Music's page and the artwork it names.
- **SponsorBlock:** `+Skips` asks `sponsor.ajay.app` by the video ID's SHA-256 4-character
  prefix (no cookies); `skips.js` skips its `music_offtopic` parts.
- **ListenBrainz:** `Scrobbler` queues listens passing `ScrobbleRule` (`ScrobbleQueue`,
  UserDefaults) and posts them to `submit-listens` with the token from the keychain
  (`TokenStore`); `ListenBrainz` builds the bodies and reads the answers. It sends on each
  listen, app activation and reconnecting (`onBackOnline`). A refused batch (400, 413) is
  resent singly (`ScrobbleQueue.refused`), as one bad listen fails it.
- **Account sync** (Settings, off at first): `AccountSyncer` sends likes, playlists (not
  private-play ones) and saved lists with the website's own write requests, and reads the
  account's liked songs (`VLLM`) on each open and every 5 minutes into Liked songs, removing
  nothing here.
  `AccountSync` diffs the library against `AccountMirror` (`account-sync.json`), orders the
  changes (playlists, saved lists, unlikes, newest likes), paces them (3 s apart, 200 a day, in
  front, online, signed in) and reads the answers. Big removals wait for Akshat; failures back
  off to an hour; a change refused three times is skipped.
- **LRCLIB synced lyrics:** `LRCLIBClient` asks `lrclib.net/api/get` (title, artist, album,
  length), then `/api/search`, over an ephemeral session with no cookies; `LRCLIB` builds the
  requests, cleans video titles and picks the best match (timed first, length within 4 s; a version
  picked by hand is kept in `lyrics-choices.json`), and
  `SyncedLyrics` reads LRC. A Settings switch turns it off. Lyrics' second lines
  (`LyricsExtras.swift`): `IndicRomanizer` for Hindi, Punjabi, Gujarati, Telugu and Kannada, else iOS
  transforms;
  translation on the phone (`TranslationSession`).
- **Page-script updates:** after a passing build, CI publishes `Web/` with each file's SHA-256
  on the `web-scripts` branch. `PageScripts` fetches it in front at most every six hours
  (raw.githubusercontent.com, no cookies) and keeps it only for the same format
  (`Web/scripts-api.txt`: bump it when scripts need new app code), a newer build and exactly the
  app's files; it runs from the next launch while every file matches (`ScriptUpdates`), and goes
  once the app is as new. Daily, `live-check.yml` plays a song signed out in WebKit with the
  same scripts and blocklist, then seeks it to 1:00; an ad, no playback or a seek that misses
  fails it.

## Siri, controls and look

- **Siri, Shortcuts and quick actions:** App Intents in the app target itself (no extension to
  sign). One shared `AppModel` owns the player, library, music service and screen state, so
  intents act on the same objects before the window; music-starting ones open the app and wait
  for the page (`waitUntilReady`). Shortcuts' playlist lists read `library.json` directly,
  never starting the player. Quick actions arrive through the app and scene delegates.
- **Controls:** the `MusicControls` WidgetKit extension offers four `ControlWidget` buttons.
  Their `AudioPlaybackIntent`s (`Shared/RemoteIntents.swift`) are compiled into both targets,
  so iOS runs them in the app's process; the extension's copy is built with `MUSIC_CONTROLS`
  and does nothing. CI ad-hoc signs both, then packages the app with the extension
  (`-controls.ipa`) and a copy without `PlugIns/`.
- **Look** — Spotify's layout: flat black pages, teal only for what is picked or playing, colour on covers,
  posters and browse tiles. `TileColor`
  (MusicCore) takes the strongest hue of a cover, or one kept for the name when it is grey, and
  paints it at one strength, darkened until white text has a 4.5 contrast. `CoverPaint` fills a
  tile from its own cover, `TilePaint` from a set hue. `SongColors` (`card`) tints the mini player,
  `PlayerBackdrop` and lyrics (lightened, so black waiting lines read). A tab pins its title and chips in a top safe-area inset;
  `listTitleBar` moves a list's name and Play into the bar once its header has scrolled away.
  `CreateCard` lies over the tabs under the dock, and `createSheets` hosts what it opens. `SideShelf` runs shelves and chips to the screen edges.
- **Options:** `OptionSheet` is every menu: `OptionsButton` for a button, `holdOptions` for a long
  press (a UIKit recognizer, so the hold never also taps), `OptionMenu` for a group that opens in
  place, `ChoiceRows` for one of several. A row closes the sheet first and acts once it is gone, so
  it can open another; a `ShareLink` needs the sheet under it and takes `optionShare`.
- **Side drawer and player swipes:** `DirectedPan`, a UIKit pan that starts only for a drag mostly
  one way and cancels the press under it, which SwiftUI's own drag does not. `pullsDrawer` puts one
  on the three main pages (not over a row of cards that can still scroll back), the open drawer has
  one to the left, and the player one downwards, from its page's top only. The artwork, mini
  player and car mode have one sideways, to change song: SwiftUI's drag took fast flicks down from the
  page, and lost to the button under it on the mini player.
- **The list playing:** `playingFrom` is its name and `playingSource` its page, which counts only
  while the name is the same (`MusicService+List`). A `PlaySource` tells a page's Play whether it is on.
  Both are kept between launches (`PlayingFrom`), for the marks and the player before Resume.
- **Album recordings:** YouTube Music's album page can name music videos for its songs, and playing its
  list always plays those. `collection` then also reads the album's playlist page (`VL` + its list),
  `takeRecordings` swaps the IDs, and the album plays as a phone list (`playsOwnTracks`).
- **Album covers:** YouTube Music gives some album songs their video's picture. An album opened here
  notes its cover per song (`albumCovers`), which the player, lock screen and queue then use.
- **Page end:** `ListeningDock` lies over the tabs and fades the page out. It measures itself, and
  `aboveDock` gives every tab page and pushed page that much bottom safe area: an inset around the
  `TabView` is not relied on to reach scroll views inside its navigation stacks.
- **Saved covers:** `ArtworkLoader` looks a downloaded cover's file up in today's Downloads folder,
  as iOS moves the app's folder on a new install and songs keep the old path.
- **Home moods:** `CatalogParser.homeChips` keeps Home's chips that browse it with `params`;
  a picked one browses Home with them. **Player:** an overlay on the app, not a
  full-screen cover, which would take the web page behind it out of the window and stop the music;
  fills the screen (`containerRelativeFrame`)
  in a scroll view, cards below (lazy; the artist's page once per artist). **Library grid:**
  `LibraryEntry` is a row, or a tile given a cover side, so the rows' options stay one.

- **Queue drags:** `DragBars` keeps the order being dragged in `QueueDrag` and writes it once, on
  release, and only if the queue is still the one shown. The bars carry a UIKit pan of their
  own, which the list, the sheet and iOS's hold to reorder wait for.
- **Overlays on the phone:** a notice (`UndoToast`) comes and goes with an animation tied to its
  value, uses `.tap` buttons and a shape that keeps missed taps. A button over a list's own page
  loses its taps to the row behind, so `JumpToPlaying` sits in the bar. Pictures that fill and clip set
  their `contentShape`; clipping alone leaves the cut-off part taking taps.
- `ListeningDock` preserves tab stacks. Queue returns to its caller. Each sheet hosts song actions.
  `SongMembership` saves or undoes a draft in one write. Search combines local matches with
  the current response. Settings groups and local search share `SettingsTopic` controls.

## Decisions

- **YouTube Music's own web player, not stream extraction.** Google's page handles the stream
  signatures, PO tokens and SABR, which break extraction clients every few weeks; what can
  break here is smaller: the ad scripts and page selectors, and those update without a
  reinstall (above). Whole-file downloads use only the page's own signed address and token.
- **Brave's method, extended.** Brave on iOS (WKWebView) blocks ads with content rules and
  scripts; its `MediaBackgroundingScript.js` makes the page look visible and resumes pauses.
  Serving one site, this app also hides every visibility signal, swallows the events, undoes
  unasked-for mutes and knows the real background state from Swift. Wrapped functions keep their
  native `toString`, so the page cannot spot a wrapper.
- **Ads in four layers**, each a fallback for the one before: block ad requests, prune
  `adPlacements`, `playerAds` and `adSlots` from player responses (`JSON.parse`,
  `Response.json`, XHR JSON, `ytInitialPlayerResponse`), detect an ad that still plays
  (`ad-showing` / `ad-interrupting` on the player), then mute it, press skip or seek to its end.
  Ads stitched into the content stream would defeat the first two layers, as they would Brave.
- **Commands go through YouTube's own Media Session handlers** (captured by wrapping
  `setActionHandler`, as Kaset does), with player-bar buttons and the media element as fallbacks.
- **Safari's user agent suffix** (`Version/26.0 Mobile/15E148 Safari/604.1`), so Google treats
  the view as Safari for sign-in and serves the same mobile site Brave gets.
- **Spare Google account, data on the phone.** Recommendations come from a spare account;
  history and stats stay on the phone, likes and playlists reach the account only by sync.
- **Built with the newest Xcode for the phone's iOS** (Xcode 27.2 for iOS 27), the web view in
  a plain UIKit container, swipe-back off.
- **Web views are made only after iOS has launched the app:** `AppModel` is first made in
  `AppWindow`'s body or by an intent, never as a property of the `App` struct. Made earlier, the
  page crashes in UIKit's touch delivery (`_delayTouchesForEvent`) on the first touch, whatever
  the Xcode. A debug assertion in `AppModel` and `testSignInPage` guard it.
- **Reference:** Kaset (`sozercan/kaset`, MIT), a macOS client of the same design; its parser
  approach and search params are credited.

## Android

`android/` is a second app over the same page, not a port of the Swift: Kotlin and Compose screens
that copy the iPhone's layout, menus, order and words, with `Web/` packed in unchanged. A change to an
iPhone screen is made in both.

- `android.js` runs first and gives the scripts what Android's WebView lacks: the `webkit` message
  channel (over `WebViewCompat.addWebMessageListener`, YouTube Music's origin only) and a Media
  Session to read names from. `blocklist.json` is applied in `shouldInterceptRequest`.
- The web view never hears that its window is hidden, and `PlaybackService` (foreground, media
  playback) holds the wake lock, media session and notification. Closing the screen moves the web
  view out of it; the music goes on.
- `Parser` is `CatalogParser` in Kotlin, tested on the same fixtures: a change to one needs the
  other. `Store` writes the iPhone's backup format and carries along fields it does not show.
- The web view keeps its own user agent, so Google may refuse the sign-in; everything but the
  account's own lists works without it.
- `Fetcher` keeps a second, muted web view for downloads (`offline.js`, `wholefile.js`, `sabrtest.js`); the
  files play in `SavedPlayer`, Android's MediaPlayer, under the same queue, notification and lock screen.
- `PageScripts` takes newer page scripts from the `web-scripts` branch, checked by hash, as on the iPhone;
  `res/values/integers.xml` names the build its own copy is from.
- Outside requests are the iPhone app's: YouTube Music, its artwork, LRCLIB, SponsorBlock, ListenBrainz once
  connected, and the page scripts.

## Rejected

- **Spotless or a fork:** stream extraction; needs Rust, ffmpeg and a heavier macOS build.
- **Home server with yt-dlp and a Subsonic app:** an always-on machine storing song copies.
- **Modified YouTube Music IPAs:** Google's binary repackaged by strangers.

## Code map

| Path | Job |
|---|---|
| `MusicApp/App/MusicApp.swift` | Injects `AppModel` objects, sets dark mode and teal tint, checks scripts on foreground |
| `MusicApp/App/AppModel.swift` | Shared player, library, service and navigation. Retries failed launch reads |
| `MusicApp/App/RootView.swift` | Tabs over the web page, side drawer, mini player, the player over them, queue |
| `MusicApp/App/MusicIntents.swift`, `MusicIntentEntities.swift` | Siri and Shortcuts actions, phrases, choices |
| `MusicApp/App/QuickActions.swift` | Icon actions and their app and scene delegates |
| `MusicApp/App/WakeAlarm.swift` | The AlarmKit wake-up alarm and its Play intent (Settings section: `Screens/WakeAlarmSection.swift`) |
| `MusicApp/App/DemoLibrary.swift`, `UITests/` | A made-up library and the screen test, simulator only |
| `MusicApp/App/TestPanel.swift` | Checks, counters and log (Settings → About & diagnostics) |
| `MusicApp/Catalog/MusicService.swift` | Page requests and parsing, `+Playing` (source, sleep timer, queue), `+Queue` (what follows the queued songs: edits, shuffle, radio tuning, refills), `+Bedtime` (the timer that starts by itself), `+Lists` (album and playlist menus), `+Skip` (Next with Undo), `+Shortcuts` (Siri), `+Discovery` (suggestions, releases, Spotify import), `+Downloads` (lists) |
| `MusicApp/Catalog/LibraryStore.swift` | Saves the phone library (`LocalLibrary`) as JSON; `+Playlists` organizes them, `+Hiding` keeps songs out, `+Search` recent searches |
| `MusicApp/Catalog/AutoBackup.swift` | The daily library copy in a chosen folder (bookmark, coordinated write) |
| `MusicApp/Catalog/ArtworkLoader.swift` | Artwork in memory and on disk |
| `MusicApp/Catalog/LRCLIBClient.swift`, `Scrobbler.swift`, `AccountSyncer.swift` | The LRCLIB lyrics request, the ListenBrainz sender, account sync |
| `MusicApp/Screens/` | Shared components and player styles, the item and picked-songs menus (`ItemActions`, `ListActions`), one file per screen or Settings section |
| `MusicApp/Player/PlayerController.swift` | Owns the web view, connection and commands; `+Background` (keep-alive, watchdog), `+Page` (scripts, rules, page messages), `+Audio` (lock screen, audio session), `+Saved` (playing downloads), `+Skips` (SponsorBlock), `+Speed` (speed and pitch), `+Part` (repeating a part) |
| `MusicApp/Player/PageScripts.swift` | Page files: the app's own or newer tested ones from GitHub |
| `MusicApp/Player/KeepAlive.swift` | The silent loop that keeps the app running |
| `MusicApp/Player/NowPlayingCenter.swift` | Lock-screen info, artwork and remote commands |
| `MusicApp/Player/OfflineTest.swift` | Saving songs: joins pieces or whole files, repackages, checks, hands them to Downloads |
| `MusicApp/Player/Downloader.swift` | The download queue and its hidden page: starts, watches, retries; `+Results` (whole files, kept songs) |
| `MusicApp/Player/Downloads.swift` | The downloaded songs: files, artwork copies, storage limit, removal |
| `MusicApp/Player/SavedPlayer.swift` | Plays one downloaded file with `AVPlayer`, reporting a `PlaybackState` |
| `MusicApp/Player/WebEventProxy.swift`, `WebViewContainer.swift` | WebKit delegate and message handler as closures; the web view in a plain UIKit container |
| `MusicApp/Player/CrashRecorder.swift` | The last run's MetricKit crash reports, into the Tests log |
| `MusicApp/Player/TestRecords.swift` | Playback state, ad tally, test counters, switches, the event log, small UserDefaults stores |
| `Shared/RemoteIntents.swift` | Play/pause, next, previous and like actions for Siri, Shortcuts and the controls |
| `MusicControls/MusicControls.swift` | The Control Center and lock-screen controls |
| `MusicCore/` | Pure logic, tested on Linux, one file per subject, named for it: background policy (`BackgroundPolicy`, `AwayResume`, `ReconnectResume`, `InterruptionResume`, `PageRecovery`); `Catalog` and `CatalogParser` (every response read; anonymous fixtures in `Tests/…/Fixtures`); `LocalLibrary`, `UpNext` and `AccountSync`; the library file (`LibraryFile`, `LossyDecoding`, `LibrarySaver`, `LibraryBackup`); downloads (`OfflineTake`, `OfflineLibrary`, `OpusRepackager`, `DownloadQueue`); `ScriptUpdates`; tests in `Tests/MusicCoreTests` |
| `Web/*.js`, `Web/blocklist.json`, `Web/scripts-api.txt` | Page scripts, request rules and their update format (above) |
