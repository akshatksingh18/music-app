# Features

What the app does now, by area, and its accepted scope. How each part works: `architecture.md`.

## Playing

- YouTube Music's mobile site runs in the app, signed in with a spare Google account, behind
  dark native screens with a teal accent: Home, Search and Library tabs and a mini player
  above the tab bar (progress line; swipe to skip; long-press for the song's menu; with nothing
  playing it resumes the last song where it stopped, from the start if within 8 s of the end).
- **Ads removed** in four layers (`architecture.md`); switchable to compare.
- **Data saver:** the page's player uses its lowest video quality while no video shows.
- **Speed** (player menu): 0.75–2×; Pitch follows speed gives sped-up or slowed sound (kept).
- **Video view:** the player's Video button shows the song's video in place of the artwork
  (about 480p; remembered; not over lyrics or downloads); a corner button tries Picture in
  Picture (experimental).
- **Plays locked, in other apps or across app switches:** undoes pauses and mutes the page
  did not ask for, keeps the app running with a silent loop, presses play when music stops on
  its own, and reopens the last song if iOS ends the page (not his pauses, calls or headphones
  out). Settings, each on by default: **Resume on reconnect** (headphones, Bluetooth or the
  car back within 10 minutes with nothing pressed plays again; never the speaker or AirPlay);
  **Long mixes carry on** (tracks of 20+ minutes resume where left, the last 30 kept, from
  the last minute they start over; back 15 s, forward 30 s); **Skip non-music parts** (music
  videos skip SponsorBlock's `music_offtopic` parts as play reaches them, not when seeked
  into; not downloads).
- **Lock screen and Control Center:** title, artist, artwork, play/pause, next, previous and
  scrubbing (WebKit's; the app's own remain in Tests for comparison).
- **Full player:** playing-from, big artwork (double tap likes: a heart flash and a light
  haptic), like, scrubber, shuffle, previous, play/pause, next, repeat (off, all, one), output
  picker, queue, next song and the two after (opens the queue), today's removed-ad count,
  sleep timer (15–90 minutes, end of the song, after 3 or 5 songs or the phone list playing;
  while it runs, Add 10 minutes or One more song), car mode (large type, three big buttons,
  swipe to skip, screen kept awake) and private session.
- **Lists from the phone** (liked songs, phone playlists, saved lists) play like an app's own:
  Previous goes back a song (restarts after 3 s), Shuffle reshuffles the rest, Repeat all
  restarts it. Their shuffles spread each artist's songs apart (none back to back
  unless one artist has most of the list). **Smart shuffle** (sparkles beside Shuffle on liked
  songs and phone playlists, kept): a suggested song after every three (radios of its first
  three songs, up to 30, none in the list); the queue marks them, + adds one, Repeat all skips
  them.
- **Downloads**, Spotify-style: Download in a song's menu, on album and playlist pages, and in
  Liked songs and phone playlists (the button cancels or removes; rows mark downloaded and
  waiting songs). Library → Downloads shows progress, speed, the queue, why it is paused,
  Cancel all and Try again, and keeps the screen on. A hidden muted page plays each song at up
  to 16×, so downloading needs the app open and online and counts a play; it waits for Wi-Fi
  (unless Settings → Offline allows mobile data) and 1 GB free. Downloaded Liked songs and
  phone playlists stay in step (songs added later download; one removed by hand stays
  removed). **Smart downloads** (Settings → Offline) keep On repeat on the phone. Songs
  are kept as CAF (repackaged WebM/Opus) with artwork and lyrics until removed. **Offline
  mode** (Settings → Offline, banner to undo) plays only downloads and pauses downloading.
  Keep songs played to the end (off by default) keeps those too. Downloads finds, sorts
  (recent, title, artist, album, most or recently played), plays and shuffles; Storage shows
  each list's size and free space and removes downloads unplayed in 90 days; lists show
  downloaded songs only. Offline, downloads play from the phone and lists play only their
  downloaded songs (others dimmed); history, stats, Resume and the lock screen follow. A limit (500 MB to 10 GB, 2 GB default) removes unliked, least recently played songs
  first; Remove download (song menu) and Remove all (Settings).
- **Queue:** the last five played (tap: play next), the song playing, the app's queued songs
  (reorder, remove, clear with Undo, Sort: shuffle, title, artist, length or reverse; Edit
  picks several to play next or remove; a song's menu removes its artist's), then the rest of
  the phone list or YouTube Music's queue (tap to jump), with lengths and, for a list that
  ends, Ends at (its finish time); Save as playlist. Queued songs and the phone list playing
  survive closing the app (Resume carries on with them, not a radio).
- **Every song's menu:** its plays here and when last (90 days), play, play next, add to
  queue, start radio, like, add to playlist (New playlist; a checkmark marks playlists that
  have it; tap to take it out), go to album or artist, share a YouTube Music link or its QR
  code (made on the phone), Never play, Snooze, Don't suggest and Don't play its
  artist. Swipe right on a playlist or queue song: Play next or Add to queue.
- **Never play this song / Don't play an artist** (song or artist menu): skipped whenever it
  starts (radio, YouTube Music's queue, mixes), left out of lists from the phone, history and
  playlist suggestions; tapping a song directly still plays it once. An artist matches by page or
  by name among a song's credited artists. **Snooze for 30 days** skips a song the same way
  until then. **Don't suggest this song** (Spotify's "less of this"; up to 500) or **<artist>**
  (Deezer's Manage My Recommendations) keeps it from Discover, Suggested songs and Smart
  shuffle but still plays. Library → Hidden lists all five; swipe to undo.
- **Plays count after 30 s** (or half of a song shorter than a minute), as Spotify counts
  streams, so skips stay out of history, stats and mixes.
- **Private session** (player menu): songs played stay out of history, stats, mixes and
  scrobbles; it ends six hours after the last song or when turned off. A phone playlist's
  More → Keep plays private does this for its own songs played from it (Spotify's taste
  profile exclusion; the player, the playlist and its Library row say so).

## Lyrics

- In the full player, in place of the artwork (until turned off): time-synced lines from
  LRCLIB, else YouTube Music's plain text (marked not timed), else LRCLIB's, source shown.
  Settings can turn LRCLIB off.
- Spotify-style: the line being sung fills in word by word (word stamps when present, else paced
  across the line) in the upper third, sung lines fade above it, tapping a line jumps there, and
  an expand button opens them full screen with play, previous and next (screen kept on while
  playing).
- **Share lyrics** (also full screen): up to five lines in a row (the sung one first) as an
  image card with artwork, title and artist on a dark shade of the artwork's colour.
- **Timing nudge** (timed lyrics): earlier or later in quarter seconds, kept per song.
- **Pronunciation and Translation** (speech-bubble button on the lyrics, kept): a second line
  under each line. Pronunciation spells lines in other scripts in Latin letters: Hindi and
  Punjabi the way people type them ("pyaar"), Japanese by its readings, the rest with iOS's
  transliteration. Translation: Apple's on-device, into the phone's language; both work full
  screen.

## Finding music

- **Home:** offline, Your downloads comes first (Play, Shuffle, the latest twelve, See all);
  then Jump back in (six lists played lately, with Liked songs; long press removes one, with
  Undo), Listen later (cards; See all), Recently played, Your week, Made for you, New from artists you follow (about a year of albums and singles), the
  account's YouTube Music shelves (song lists as rows, the rest as cards) and Your playlists
  (pins first). Settings → Home hides any (Show all). It reloads after 30 minutes or a sign-in
  change; a sign-in card shows when signed out.
- **Made for you,** made on the phone from history: On repeat, a mix per top artist, Rediscover,
  a time-of-day mix (songs played around this hour in 30 days), Forgotten favourites (liked,
  unplayed in 30 days, not the 20 liked last, reordered daily), A year ago (to 5 years: this
  month's top songs then), Recently liked (newest 25), Discover (weekly: radios of three top
  songs, none played or liked; long press names them and offers New picks), New finds (first
  heard in 30 days). Long press: shuffle, queue or save.
- **Search:** suggestions while typing (searches, then songs, artists and lists), recent
  searches, moods and genres pages, "In your library" first (matching phone playlists and liked
  or played songs), then grouped results (top result with Play and Radio, songs, albums,
  playlists, artists, videos) and filters for songs, albums, artists and playlists.
- **Album and playlist pages:** artwork, artist link, year, length and your plays, Play,
  Shuffle and Download, the whole track list (later tracks fill in, up to 5,000; tap one to
  play from it; Find from 15 tracks, every word in title, artist or album), the shelves under
  it, and Save to Library (on the phone only). Its menu (anywhere) also has Play next and Add
  to queue for all its songs (up to 500), Add songs to playlist (or a new one named after it)
  and Like all songs.
- **Artist pages:** photo, Shuffle and Mix, top five songs (All opens the full list), albums,
  singles, videos, similar artists, your liked songs by them (Download, Shuffle, Show all), You
  play most, plays since, rank over 30 days, and Follow (followed come first in Library →
  Artists and feed Home's new releases).
- **See all** on shelves (Home, moods, artist and album pages): YouTube Music's own "More" page
  as a grid of cards or songs with Play all; a song shelf without one shows all its songs.
- Tapping an album, playlist or artist anywhere opens its page; radios and mixes play.

## Library (on the phone)

- **Liked songs:** length, artist chips (3+ liked songs), search and sort (most or recently
  played too); its sort menu also has Select songs (as a playlist's Edit; remove unlikes with
  Undo), Share song list, Remove duplicates and Not played yet (no play in history or any
  month, such as Spotify imports).
- **Continue:** liked songs or a phone playlist played part way shows Continue: <song>
  under Play until it ends.
- **Undo** (above the mini player, 6 s): unliking, hiding, snoozing, removing a
  playlist's songs, deleting a playlist.
- **Phone playlists:** create, rename, reorder, remove, delete (asks), pin, sorted in Library
  by your order, recently played or changed or name (kept; or downloaded only), duplicate, a
  description (searched, shared), four-artwork covers or a cover photo (More), new songs at
  the end or top, Edit to pick songs (play next, queue, add to another playlist, remove with
  Undo), length, find, sort (title, artist, most or recently played, your order), song
  notes (swipe right → Note, Spotify's; shown under it, shared), Combine with another,
  Suggested songs (radios of three newest songs, none in it or hidden; + adds, Refresh).
  More → Add songs I like here too (Spotify's Save locations: liked songs join it, not
  imports; unliking leaves them), Share song list, Remove duplicates (same song, or title
  and main artist; Undo). Settings → Like songs you add to playlists (Apple Music's; off at
  first; not Save as playlist).
- **Smart playlists** (Library → +): liked, played or both with playlists, by artist, title
  words, downloaded only, played or not in 7/30/90 days, least plays, order and limit; kept
  current. Edit, Save as playlist, Delete; long press plays; in search, Siri and backups.
- **Bookmarks** (Pocket Casts'): the player's menu bookmarks the moment a song is at (one
  within 5 s replaces it; 200 kept); Library → Bookmarks plays each from there, swipe deletes
  with Undo, a long press shares a link from the moment; a song's menu plays from its
  bookmarks; in backups. The player's menu shares a link from now. Smart playlists duplicate.
- **Listen later** (Tripod's Someday list): a song's, album's or playlist's menu saves it
  (300 kept); Library → Listen later, oldest first; a song leaves once played, a list once
  started; swipe removes; Play the songs; in backups.
- **Search, folders, pins:** Library's search finds songs (liked, playlists, downloads, played
  lately), playlists and folders, saved albums and followed artists; a playlist's long press
  files it in a folder (rename or remove it; its playlists stay; Play, Shuffle or Download
  its songs as one list, also on a long press, private playlists left out); up to six albums,
  playlists or artists pin as cards at the top (Pin to Library); saved albums sort by title or
  artist, followed artists by name or follow; a played-most artist's long press plays your top songs.
- **Plays** are kept 90 days for Recently played, stats, mixes and Resume (History page
  hidden); Settings → Your library → Export listening history shares them as CSV; Clear
  listening history clears them, the months and skips (asks first).
- **Saved and account lists:** albums and playlists saved in the app, then the account's own;
  the artists played most and the ones followed.
- **Your stats:** minutes, plays, streak, artists, a bar per day, the listening clock (plays
  per hour; busiest weekday over 30 or 90 days), top songs and artists (Show all; top artist's
  share; long press: top songs), new artists and songs, albums for 7, 30 or 90 days (play,
  shuffle or save the top 50), **Songs you skip** (left before counting, 3+ times, with the
  skip rate; not in private sessions), and Your week (minutes against last week, top song and
  artist, new artists and songs, streak; also a Home row). **Months** keep listening past the
  90 days (plays, minutes, top 50 songs, top 20 artists, first song; in backups), with each
  month's change and top artist's share, playing it or its top songs. **Your year** adds its
  months up (minutes, plays, first song, top five songs and artists, biggest month), or earlier
  years or **All time** (Replay's: every month kept, since when; Year by year: each year's
  minutes, change, top artist and song); it plays or saves its top songs and shares a card.
  **Milestones:** round numbers passed (minutes, an artist's or song's plays) and the
  month (a song's plays it). **Share receipt** (period, month or year menu): top ten songs
  with plays, then totals, as text (Wrapped's Listening Receipts).
- **Import from Spotify** (Library → +): a data export's `YourLibrary.json` and
  `Playlist…json`; songs are matched on YouTube Music by title and artist into Liked songs and
  a phone playlist each. It runs on after the screen closes, shows progress, can stop (keeping
  finds) and lists misses. **Listening
  history:** `StreamingHistory…json` (or extended `Streaming_History_Audio…json`) files fill
  Stats → Months and Your year before the app (plays of 30 s+, no podcasts; a second import
  replaces its months); each month's top ten songs are found on YouTube Music to play.
  **CSV playlists** (same screen): Exportify's, another app's or this app's Export as CSV
  (Liked songs' sort menu, a playlist's More) each become a playlist named after the file; a
  `video_id` column picks that exact song.
- **Backup** (Settings → Your library): the library as a JSON file in Files or iCloud Drive;
  restoring adds what is missing (nothing is removed). **Automatic backup:** pick a folder once;
  a copy goes there daily when the app goes to the background. Older library files still read.

## Scrobbling

- **ListenBrainz** (Settings → Scrobbling, off until a user token is connected): a song counts
  once half of it, or 4 minutes, has played (over 30 s), downloads included; it sends title,
  artist, album, length, start time and the YouTube Music link, plus Playing now. Not for
  private plays or hidden songs. Listens wait on the phone (up to 1,000) when there is no
  connection and go when the app comes back; Disconnect forgets the token and the waiting ones.

## Siri, Shortcuts and controls

- **Siri and Shortcuts:** Play liked songs (shuffled or not), Play a playlist (smart too), Play
  a mix, Play my top songs (30 days, month, year, all time), Play my <artist> songs (50 most
  liked artists), Play my downloads (offline too), Resume, Search and play, Like this song,
  Play or pause, Next or Previous song, Set sleep timer. Those starting music open the
  app and wait for the page; the rest work in the background. **Recognize and
  play:** a Shortcut recipe (`setup.md`) passes Shazam's match to Search and play.
- **Wake-up alarm** (Settings, experimental, AlarmKit): rings with the phone's alarm sound,
  once or on chosen weekdays; Play opens the app and plays a phone or smart playlist
  (Shuffle optional).
- **Icon quick actions:** Search, Resume, Shuffle liked songs, Mix for now.
- **Control Center and lock-screen controls:** play/pause, next, previous and like, in a small
  extension shipped as a second IPA (`…-controls.ipa`), since it needs a free app slot
  (`setup.md`); the plain IPA has everything else.

## Status and tests

- **VoiceOver:** every control has a spoken name (menus, sort, timers, repeat and lyrics state,
  the scrubber's position), covers and decorative icons are skipped, the mini player opens the
  player with previous and next as actions, the artwork offers Like, and unplayable songs say why.
- Notices for no connection (the page reloads when it returns) and for "YouTube Music did
  not load" with Try again.
- **Settings:** account and sign-in page, ad removal, keep-alive, lock screen, non-music
  skips, Offline, backup, Scrobbling, Home, LRCLIB, Tests and log.
- **Tests panel:** counters (songs, ads and how they ended, background play, keep-alive,
  resumes, unmute fixes, watchdog presses, page reloads, lock-screen presses), switches for ad
  removal, own lock-screen controls and keep-alive, and a log kept on the phone.
- **Offline test** (Tests → Offline test): each try at saving a song (newest six), whether the
  file is the whole song and plays in iOS, and Play saved file.

## Accepted scope

- **Phase 1, core** (built): own screens in a plain style, library on the phone. Mockups come
  first for screen changes, except where Akshat gives a free hand.
- **Phase 2, extras Akshat picked:** mixes, Spotify import, LRCLIB lyrics, SponsorBlock
  skips, ListenBrainz scrobbling (each approved; what they send: `CLAUDE.md`), stats, App
  Intents, quick actions, Control Center controls (all built), and an Apple Watch remote (not
  built: it needs an app slot; the Watch's Now Playing already works).
- **Phase 3, hardening:** page scripts updated from Akshat's own GitHub without a reinstall,
  checked by a pinned hash (a network request to approve); a scheduled CI check that ads and
  playback still work.

## Out

- CarPlay: needs an Apple entitlement a free Apple ID cannot get.
- Downloading in the background or without playing: the web player streams only, so each
  download is a muted, sped-up play on a hidden page while the app is open.
- iCloud sync and push: not open to a free Apple ID.
- Crossfade: needs two players.
- Sleep-timer fade and an equalizer: iOS keeps a web page's media volume fixed and gives no
  audio processing for it.
- A like button on the lock screen: iOS shows it only for some players and not reliably.
- Playing on another device (Spotify Connect style): the in-app web player has no way to hand
  its session to another device.
