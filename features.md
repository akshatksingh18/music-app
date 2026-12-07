# Features

## Phase 0 test build (built)

- YouTube Music's mobile site in the app, signed in with a spare Google account.
- Ad removal in four layers (architecture.md), switchable for comparison.
- Plays on with the phone locked or another app open: resumes pauses and undoes mutes the page
  did not ask for, keeps the app running with a silent loop, presses play when music stops on its
  own, and reopens the last song where it was if iOS ends the page. Pauses for headphones out,
  calls that do not resume, and his own pauses.
- Lock-screen and Control Center title, artist, artwork, play/pause, next, previous and scrubbing,
  switchable against WebKit's own.
- Tests panel: songs started, ad data removed, ads detected and how they ended, the longest
  unbroken background play, keep-alive state, resumes, unmute fixes, watchdog presses, page
  reloads and reopenings, lock-screen presses (app and WebKit), switches for ad removal, own
  lock-screen controls and keep-alive, and a log kept on the phone.

## Phase 1 core app (built, build 5 in testing)

- Dark app with a teal accent; Home, Search and Library tabs, a mini player above the tab bar,
  and the YouTube Music page kept behind them (Settings shows it for signing in).
- **Home:** the account's YouTube Music home shelves (song lists as rows with Play all, the rest
  as cards), then local and saved playlists.
- **Search:** recent searches, moods and genres pages, grouped results (top result with Play and
  Radio, songs, albums, playlists, artists, videos) and filters for songs, albums, artists and
  playlists; an artist opens their songs with Play and Shuffle.
- **Every song's menu:** play, play next, add to queue, start radio, like, add to playlist.
- **Full player:** playing-from, big artwork, like, scrubber, shuffle, previous, play/pause, next,
  repeat (off, all, one), output picker, queue, and today's removed-ad count.
- **Queue:** the song playing, the app's queued songs (reorder, remove, clear), then the rest of
  the phone list or YouTube Music's own queue (tap to jump).
- **Library on the phone:** liked songs, history (90 days), local playlists (create, rename,
  reorder, remove, delete), the artists played most; plus the account's saved playlists and albums.
- **Settings:** account state, the page, ad removal, keep-alive and lock-screen switches with
  today's ad counts, and Tests and log.

## 0.6.0 additions (built, build 6 in testing; Akshat gave a free hand, no mockup round)

- **Album and playlist pages:** artwork, artist link, year and length, Play and Shuffle, the
  track list (tap a track to play the list from it), and the shelves under it.
- **Artist pages:** photo, Shuffle and Mix, top five songs (All opens the full list), albums,
  singles, videos, similar artists, and how often the artist was played here.
- Tapping an album, playlist or artist anywhere opens its page; radios and mixes still play.
- **Song menus** add Go to album, Go to artist (or More by the artist), Share (a YouTube Music
  link through the share sheet), Shuffle for lists, and New playlist inside Add to playlist.
- **Lyrics** in the full player, in place of the artwork: time-synced lines from LRCLIB that
  follow the song, else YouTube Music's own plain text (marked as not timed), else LRCLIB's plain
  text, with the source shown (0.7.0). Settings can turn LRCLIB off. Since 0.8.0 they look like
  Spotify's: the line being sung fills in word by word (by word stamps when the lyrics have
  them, else paced across the line) and sits in the upper third, lines already sung fade away
  above it, tap a line to jump there, and an expand button opens them full screen with play,
  previous and next.
- **Sleep timer:** pause after 15–90 minutes or at the end of the song, from the player.
- **Search suggestions** while typing: searches, then songs, artists and lists.
- **Home:** Recently played, and Made for you (On repeat, a mix per top artist, Rediscover),
  all made on the phone from the history.
- **Your stats** in Library: minutes, plays, streak, artists, a bar per day, busiest hour, top
  songs and artists for 7, 30 or 90 days.
- **Queue:** Save as playlist. **Mini player:** resumes the last song when nothing plays, and
  shows a thin progress line.
- In-app play and pause now count as Akshat's own presses, so a pause in the app is not undone
  by the background layers after locking the phone.

## 0.8.0 additions (built, build 8 in testing)

- **Import from Spotify** (Library → +): pick `YourLibrary.json` and the `Playlist…json` files
  of a Spotify account-data export in Files; each song is found on YouTube Music by title and
  artist (same title, overlapping artist), liked songs join Liked songs and each playlist
  becomes a phone playlist. It keeps running when the screen closes, shows progress in Library,
  can be stopped (keeping what was found), and lists the songs not found.
- **Your week** on Stats: minutes against last week, top song and artist, artists new this week,
  streak.
- **Time-of-day mix** in Made for you (Morning, Afternoon, Evening or Late night mix): songs
  played around this hour in the last 30 days.
- **Liked songs** can be searched (title, artist, album) and sorted (recently liked, title,
  artist).
- **Swipe right** on a song in History, a playlist or the queue: Play next (full swipe) or Add to
  queue.

## 0.9.0 additions (built, build 9 in testing)

- **Siri and Shortcuts:** Play liked songs (shuffled or not), Play a playlist (Siri knows the
  phone playlists by name), Play a mix (this time of day, On repeat, Rediscover, Recently
  played), Resume, Search and play, Like this song, Play or pause, Next song and Set sleep
  timer. The ones that start music open the app and wait for the page; the others work while
  the app plays in the background. Phrases are like "Play my liked songs in Music App".
- **Icon quick actions** (long press the icon): Search, Resume (with the last song), Shuffle
  liked songs, Mix for now.
- **Library backup** (Settings → Your library): saves likes, playlists, history and searches as
  a JSON file in Files or iCloud Drive, and restores one by adding what is missing (nothing on
  the phone is removed). Guards against losing the library if the sideloaded app is deleted.
- **Car mode** (player menu): song in large type, three huge buttons, swipe left or right to
  skip, screen kept awake.
- **Double tap the artwork** to like a song, with a heart flash; likes give a light haptic.

## 0.10.0 additions (built, build 10 in testing)

- **Never play this song** (any song's menu): the song is skipped whenever it starts (radio,
  YouTube Music's queue, mixes) and left out of lists from the phone; tapping it directly still
  plays it once. Library → Hidden songs lists them; swipe to unhide.
- **Automatic backup** (Settings): pick a folder once (iCloud Drive keeps it off the phone); a
  copy of the library is saved there each day when the app goes to the background.
- **Playlists:** four-artwork covers, pin to the top of Library, duplicate, find and sort inside
  a playlist (title, artist or your order), total length, and Delete now asks first.
- **Mini player:** swipe left for the next song, right for the previous one.
- **Listening clock** on Stats: plays per hour of the day.
- Library files from older versions still read when new fields are added (a missing field
  starts empty instead of failing the whole file).

## 0.11.0 additions (built, build 11 in testing)

- **Suggested songs** under each phone playlist: YouTube Music's radios for three of its songs
  (the newest additions first), taken in turn, without songs already in it or hidden; + adds
  one, Refresh fetches more.
- **Lyrics timing** (timer button on timed lyrics): nudge the lines earlier or later in quarter
  seconds when a song's lyrics run ahead or behind; kept per song.
- **Private session** (player menu or History): songs played stay out of history, stats and
  mixes; it ends six hours after the last song or when turned off.
- **History cleanup:** swipe left to remove a play; Clear history (asks first).
- **Follow artists** (Follow on an artist's page): Library → Artists lists them first, and Home
  shows "New from artists you follow": albums and singles from about the last year, read from
  their artist pages (no new kind of request).

## 0.12.0 additions (built, first shipped in build 13; from a full audit as a user)

- **Phone lists play like an app's own:** in liked songs, phone playlists and saved lists,
  Previous goes back to the song before (restarts the song after 3 s), Shuffle reshuffles
  what is left, and Repeat all starts the list again at its end.
- **Plays count after 30 s** (or half of a song shorter than a minute), as Spotify counts
  streams, so skipped songs no longer fill history, stats and mixes.
- **Resume where you left off:** the mini player and Resume pick up the last song at the
  position it stopped (from the start if it was in its last 8 s).
- **Jump back in** on Home: a grid of up to six lists played recently (albums, playlists,
  phone playlists, liked songs); Your playlists on Home follow pins and show covers.
- **Save to Library** on any album or YouTube Music playlist page: kept in the phone library
  (Library → Albums, Playlists), without changing the account.
- **Search shows "In your library"** first: matching phone playlists and liked or played songs.
- **Sign-in card** on Home when the page is signed out; **offline notice** when the phone has
  no connection, and the page reloads by itself when it comes back; "YouTube Music did not
  load" with Try again.
- **Artwork cache:** covers are kept in memory and on disk at the size shown, so lists stop
  flickering and refetching; Home no longer reloads each time it comes back into view (only
  after 30 minutes or a sign-in change).

## 0.13.0 additions (built, build 13 in testing; approved by Akshat on 7 December)

- **Offline test** (Settings → Tests and log → Offline test → Save played songs): copies the
  audio of songs played, as the page hands it to its media buffer, into files on the phone (the
  newest six), reports how the page plays and whether each file is the whole song and plays in
  iOS, and plays a saved file without the page. A test of whether offline listening can be
  built; no new request. Off by default; switching it reloads the page.
- **Control Center and lock-screen controls** (play/pause, next, previous, like) in a small
  extension, run in the app through the shared remote-control actions. Shipped as a second IPA
  (`…-controls.ipa`), since the extension needs a free app slot (setup.md); the plain IPA has
  everything else.

## Accepted scope after phase 0

- **Phase 1, core:** own screens in a plain style: home, search, full player, queue, library
  (likes, playlists, history) stored on the phone. Mockups first.
- **Phase 2, extras Akshat picked:**
  - Mixes from his listening (Daylist / Discover-style; built in 0.6.0 and 0.8.0) and Spotify
    import from a Spotify data export (built in 0.8.0).
  - Synced lyrics from LRCLIB (approved and built in 0.7.0), with YouTube Music's plain lyrics
    as the fallback.
  - Listening stats, a weekly recap and streaks, in a plain style (built in 0.6.0 and 0.8.0).
  - Apple Watch remote (skip, like, now playing; not built: needs a Watch target and its own
    app slot; the Watch's own Now Playing already shows the app's lock-screen controls), App
    Intents for Shortcuts and the icon's long press (built in 0.9.0, in the app itself) and
    Control Center controls (built in 0.13.0, in WHOOP's slot once FlowState replaces it).
- **Phase 3, hardening:** page scripts updated from Akshat's own GitHub without a reinstall,
  checked by a pinned hash (a network request to approve); a scheduled CI check that ads and
  playback still work.

## Out

- CarPlay: needs an Apple entitlement a free Apple ID cannot get.
- Offline downloads by request: the web player streams only and would need stream extraction;
  saving songs as they play is under test (0.13.0) before anything is decided.
- iCloud sync and push: not available to a free Apple ID.
- Crossfade: needs two players; later, if wanted.
- Sleep-timer fade and an equalizer: iOS keeps a web page's media volume fixed and gives no
  audio processing for it.
- A like button on the lock screen: iOS shows it only for some players and not reliably.
- Playing on another device (Spotify Connect style): the in-app web player has no way to hand
  its session to another device.
