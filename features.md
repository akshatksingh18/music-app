# Features

What the app does now, by area, and its accepted scope. How each part works: `architecture.md`.

## Playing

- YouTube Music's mobile site runs hidden, signed in with a spare Google account, behind
  Spotify-style native screens: soft black, teal accent, the song's artwork colour on the mini
  player, player and lyrics card and faintly atop each tab; a teal button opens Settings. Home,
  Search and Library tabs (tapping the one in front goes back to its start) and a mini player
  above the tab bar (progress line; swipe to skip; long-press for its menu; with nothing playing
  it resumes the last song).
- **Ads removed** in four layers (`architecture.md`); switchable to compare.
- **Audio only:** the page's player uses its lowest video quality, since no video shows.
- **Speed** (player menu): 0.75–2×; Pitch follows speed (kept) gives sped-up or slowed sound.
- **Plays locked, in other apps or across app switches:** music stopped by the page or iOS plays
  again by itself; Akshat's pauses, calls and unplugging stay paused, and after a call only
  music that was playing resumes. Settings, each on by default: **Resume on reconnect**
  (headphones, Bluetooth or the car back within 10 minutes, nothing pressed, plays again; never
  the speaker or AirPlay); **Long mixes carry on** (tracks of 20+ minutes resume where left, the
  last 30 kept, starting over in the last minute; back 15 s, forward 30 s); **Skip non-music
  parts** (music videos skip SponsorBlock's `music_offtopic` parts as play reaches them, not
  seeked into; not downloads).
- **Lock screen and Control Center:** title, artist, artwork, play/pause, next, previous and
  scrubbing.
- **Full player:** the song's colour fading down behind it, playing-from, big artwork that eases
  back while paused (double tap likes, with a heart flash and haptic), like, a bar that thickens
  while dragged, shuffle, previous, a big round play/pause, next, repeat (off, all, one), output
  picker, Up next · Lyrics · Related tabs, next song and the two after (opens the queue), a line
  while a sleep timer or private session is on (a small pill), sleep timer (15–90 minutes, end
  of the song, after 3 or 5 songs or the phone list; while it runs, Add 10 minutes or One more
  song), car mode (large type, three big buttons, swipe to skip, screen kept awake), private
  session and **Related** (YouTube Music's Related tab: similar songs, its artist's, playlists,
  similar artists). Scrolled down: cards for the lyrics (when not open above), the next five
  songs (open the queue) and the artist (picture, audience, bio; opens their page).
- **Lists from the phone** (liked songs, phone playlists, saved lists) play like an app's own:
  Previous goes back a song (restarts after 3 s), Shuffle reshuffles the rest, Repeat all
  restarts it. Shuffles spread each artist's songs apart (none back to back unless one artist
  has most of the list). **Smart shuffle** (sparkles beside Shuffle on liked songs and phone
  playlists, kept): a suggested song after every three (radios of its first three songs, up
  to 30, none in the list); the queue marks them, + adds one, Repeat all skips them.
- **Downloads:** Download in a song's menu, on album and playlist pages, and in Liked songs and
  phone playlists (the button cancels or removes). Library → Downloads shows progress, speed,
  the queue, why it waits, Cancel all, Try again. A hidden muted page fetches each song's whole
  file in about 1 s (⚡), else plays it at up to 16× (app open, online; counts a play); it waits
  for Wi-Fi (unless Settings → Offline allows mobile data) and 1 GB free. Downloaded lists stay
  in step (new songs download; ones removed by hand stay so). **Smart downloads** (Settings →
  Offline) keep On repeat; Keep songs played to the end (off at first) keeps those. Songs are
  kept as CAF (repackaged WebM/Opus) with artwork and lyrics; one that won't play is skipped.
  **Offline mode** (Settings → Offline, banner to undo) plays only downloads and pauses
  downloading; offline, lists play only downloaded songs (others dimmed). Storage shows list
  sizes, free space, and removes downloads unplayed in 90 days. A limit (500 MB–10 GB, 2 GB
  default) removes unliked, least recently played songs first; Remove download (song menu) or
  all (Settings).
- **Queue:** the last five played (tap: play next), the song playing, the app's queued songs
  (reorder, remove, clear with Undo, Sort: shuffle, title, artist, Albums together, length or
  reverse; Edit picks several to play next or remove; a song's menu → Remove from queue takes
  its artist's or album's), then the rest of the phone list or YouTube Music's queue (tap to
  jump), with lengths and Ends at; Save as playlist; **Set this queue aside** (switch back
  later, Undo). **Tune this radio** (Popular, Discover, Deep cuts, moods, genres) refills a
  radio after the song, which carries on in place (not a second play). Queued songs and the
  phone list playing survive closing the app (Resume carries on).
- **Every song's menu:** its plays and when last (90 days), play, play next, add to queue,
  start radio, like, add to playlist (New playlist; checkmarks on ones that have it, tap to
  take it out), go to album or artist, share a link or QR code; Hide or snooze holds Never
  play, Snooze, Don't suggest, Keep its plays private and Don't play its artist. Swipe right
  on a playlist or queue song: Play next or Add to queue.
- **Never play this song / Don't play an artist** (song or artist menu): skipped whenever it
  starts (radio, queue, mixes), left out of phone lists, history and playlist suggestions; a
  direct tap still plays it once. An artist matches by page or by name among a song's artists.
  **Snooze for 30 days** skips a song likewise until then. **Don't suggest this song** (up to
  500) or **<artist>** keeps it from Discover, Suggested songs and Smart shuffle; it still
  plays. Library → Hidden lists these and private songs; swipe to undo.
- **Plays count after 30 s** (half a song under a minute): skips stay out of history, stats
  and mixes.
- **Private session** (player menu): songs played and searches stay out of history, stats,
  mixes and scrobbles; it ends six hours after the last song or when turned off. Keep plays
  private does this for a phone playlist's songs played from it (its More) or for one song
  (its menu; marked in the player and Library → Hidden).

## Lyrics

- In the full player, instead of the artwork (until turned off): LRCLIB's time-synced lines,
  else YouTube Music's plain text (marked not timed), else LRCLIB's; source shown.
- The sung line lights up whole in the upper third, sung lines fade above, a tap jumps to a
  line; expand opens them full screen with play, previous and next (screen kept on).
- **Share lyrics** (also full screen): up to five lines in a row (the sung one first) as a
  card with artwork, title and artist on a dark shade of its colour.
- **Timing nudge** (timed lyrics): earlier or later in quarter seconds, kept per song.
- **Pronunciation and Translation** (speech-bubble button on the lyrics, kept): a second line
  under each line, also full screen. Pronunciation spells other scripts in Latin letters:
  Hindi and Punjabi as people type them ("pyaar"), Japanese by its readings, the rest with
  iOS's transliteration. Translation: Apple's on-device, into the phone's language.

## Finding music

- **Home:** All and YouTube Music's mood chips on top (Relax, Energize, Workout…): one picked
  shows Home's shelves for that mood, All or picked again Home comes back. Offline, Your
  downloads first (Play, Shuffle, the latest twelve, See all); then eight tiles (lists played
  lately, then Liked songs, playlists, saved lists, artists; long press removes a played one,
  Undo), Speed dial (nine songs gone back to lately, recent plays weighing more; tap plays with
  radio), Pick of the day (a liked song a day, ones unplayed for 14 days first), Listen later
  (cards; See all), Recently played, Your week, Your month (in a month's first week, last
  month's minutes, top artist and song; long press plays or shares), Made for you, New from
  artists you follow (about a year of albums and singles), the account's shelves (song lists as
  rows, else cards) and Your playlists (pins first). Settings → Home hides any (Show all) or
  reorders them. It reloads after 30 minutes or a sign-in change; signed out, asks to sign in.
- **Made for you** (big cards, the name on the cover, a colour band), from history: On repeat, a
  mix per top artist, Rediscover, a time-of-day mix (songs played around this hour in 30 days),
  Forgotten favourites (liked, unplayed in 30 days, not the 20 liked last, reordered daily), A
  year ago (to 5 years: this month's top songs then), Recently liked (newest 25), Discover
  (weekly: radios of three top songs, none played or liked; long press names them and offers New
  picks; a song's menu → Grow Discover from this leads with it), New finds (first heard in 30
  days). Long press: shuffle, queue or save.
- **Search:** suggestions while typing (searches, songs, artists, lists), recent searches (long
  press removes one; Settings → Remember searches), moods and genres, "In your library" first
  (phone playlists, liked or played songs), then grouped results (top result with Play and
  Radio, songs, albums, playlists, artists, videos) and filters.
- **Album and playlist pages:** artwork, artist link, year, length and your plays, download,
  save and ⋯, Shuffle, Play, the track list (up to 5,000; Find from 15 tracks), the shelves
  under it. Its menu anywhere: Play next and Add to queue for all (up to 500), Add songs to
  playlist (or a new one named after it), Like all songs.
- **Artist pages:** photo, bio (tap for all), Shuffle and Mix, top five songs (All: the full
  list), albums, singles, videos, similar artists, your liked songs by them (Download,
  Shuffle, Show all), You play most, plays since, 30-day rank, and Follow (first in Library →
  Artists; feeds Home's new releases).
- **See all** on shelves: YouTube Music's "More" page as cards or songs with Play all; a
  song shelf without one shows all its songs.
- An album, playlist or artist opens its page anywhere (radios and mixes play), faded in a dark
  shade of its artwork's colour.

## Library (on the phone)

- **Grid view** (the button beside the chips): playlists, folders, albums and artists as
  covers three to a row; kept until switched back.
- **Liked songs:** length, artist chips (3+ liked songs), search and sort (most or recently
  played too); the sort menu has Select songs (as a playlist's Edit; remove unlikes, Undo),
  Share song list, Remove duplicates and Not played yet (no play in history or months).
- **Continue:** liked songs or a phone playlist played part way shows Continue: <song> under
  Play until it ends.
- **Undo** (above the mini player or atop the player, 6 s): unliking, hiding, snoozing,
  removing a playlist's songs, deleting a playlist, and Next 10 s+ into a song not near its
  end (back to it, where it was, unskipped).
- **Phone playlists:** create, rename, reorder, remove, delete (asks; Library → Recently
  deleted restores it for 30 days, without its downloads), pin, sort in Library (your order,
  recently played or changed, name; kept; or downloaded only), duplicate, a description
  (searched, shared), four-artwork covers or a cover photo (More), new songs at the end or
  top, Edit to pick songs (play next, queue, move to top or bottom, add to another playlist,
  remove; Undo), length, find, sort (title, artist, most or recently played, your order), song
  notes (swipe right → Note; shown under it, shared), Combine with another, Suggested songs
  (from its three newest; + adds, Refresh). More → Add songs I like here too (liked songs join
  it, not imports; unliking leaves them), Share song list, Remove duplicates (same song, or
  title and main artist; Undo). Settings → Like songs you add to playlists (off at first; not
  Save as playlist).
- **Smart playlists** (Library → +): liked, played or both with playlists, by artist, title
  words, downloaded only, played or not in 7/30/90 days, least plays, order and limit; kept
  current. Edit, Duplicate, Save as playlist, Delete; long press plays; in search, Siri,
  backups.
- **Bookmarks**: the player's menu bookmarks the moment (one within 5 s replaces it; 200 kept)
  or shares a link from it; Library → Bookmarks plays each from there (swipe deletes, Undo;
  long press shares); a song's menu plays its bookmarks; backed up.
- **Listen later**: a song's, album's or playlist's menu saves it (300 kept); Library → Listen
  later, oldest first; a song leaves once played, a list once started; swipe removes; Play the
  songs; backed up.
- **Search, folders, pins:** Library's search finds songs (liked, playlists, downloads, played
  lately), playlists, folders, saved albums and followed artists. A playlist's long press
  files it in a folder (rename or remove; its playlists stay; Play, Shuffle or Download its
  songs as one list, also on a long press, without private playlists). Up to 20 albums,
  playlists or artists pin as cards at the top (Pin to Library; a card's long press → Edit
  pins reorders or unpins). Saved albums sort by title or artist, followed artists by name or
  follow date; a played-most artist's long press plays your top songs by them. **Settings →
  Library** hides Downloads, Your stats, Listen later or Bookmarks.
- **Plays** are kept 90 days for Recently played, stats, mixes and Resume (no History page);
  Settings → Your library exports them as CSV or clears them, the months and skips (asks).
- **Saved and account lists:** albums and playlists saved here, then the account's; artists
  played most and followed.
- **Your stats** (7, 30 or 90 days): minutes, plays, streak, artists, a bar per day, the
  listening clock (plays per hour; busiest weekday over 30 or 90 days), top songs and artists
  (Show all; top artist's share; long press: top songs), new artists and songs, albums and the
  five lists played from most (a phone playlist's row plays it); play, shuffle, save the top
  50. **Songs you skip:** left before counting 3+ times, skip rate; not private sessions.
  **Your week:** minutes against last week, top song and artist, new artists and songs,
  streak; on Home too. **Months** keep listening past 90 days (plays, minutes, top 50 songs
  and 20 artists, first song, busiest day; backed up), with change and top artist's share,
  playing its top or first song. **Your year** adds its months up (minutes, plays, first song,
  top five songs and artists, biggest month, busiest day, top song month by month), as do
  earlier years and **All time** (every month kept, since when; Year by year: each year's
  minutes, change, top artist and song). It plays or saves its top songs and shares a card, or
  one per top-five artist. **Milestones:** round minutes or plays passed, and when. **Share
  receipt:** top ten songs and totals as text. **Quiz** (toolbar): top song, artist and album,
  which played more, minutes; share the score.
- **Import from Spotify** (Library → +): a data export's `YourLibrary.json` and
  `Playlist…json`, matched by title and artist into Liked songs and a phone playlist each, in
  the background (progress, Stop keeps finds, a list of misses). **Listening history:**
  `StreamingHistory…json` (or extended `Streaming_History_Audio…json`) files fill Stats →
  Months and Your year before the app (plays of 30 s+, no podcasts; a second import replaces
  its months); each month's top ten songs are found to play. **CSV and M3U playlists** (same
  screen): Exportify's, other players' or this app's Export as CSV become playlists named after
  the file; a `video_id` column or YouTube link picks that exact song.
- **Backup** (Settings → Your library): the library as a JSON file in Files or iCloud Drive;
  restoring adds what is missing, removing nothing (reads older files). **Automatic backup:**
  a daily copy in a folder picked once, made when the app goes to the background. A damaged
  entry drops alone; a damaged library file is kept aside, never just saved over; anything
  saved that is locked after a restart is read once the phone is unlocked; a failed save
  (phone full) is shown and tried again.

## Scrobbling and sync

- **ListenBrainz** (Settings → Scrobbling, off until a user token is set): a song counts once
  half of it, or 4 minutes, has played (over 30 s), downloads included; it sends title,
  artist, album, length, start time and the YouTube Music link, plus Playing now; not private
  plays or hidden songs. Offline, up to 1,000 listens wait, sent when back online; a refused
  one is lost alone; Disconnect forgets the token and them.
- **Account sync** (Settings, off at first): likes, playlists (not private-play ones) and saved
  lists go to the account 3 s apart, 200 a day, app open; playlists as private copies (no order,
  notes, covers). The account's new likes join Liked songs (on open, every 5 minutes); nothing
  here is removed; large removals wait for you.

## Siri, Shortcuts and controls

- **Siri and Shortcuts:** Play liked songs (shuffled or not), Play a playlist (smart too), Play
  a mix, Play my top songs (30 days, month, year, all time), Play my <artist> songs (50 most
  liked artists), Play my downloads (offline too), Resume, Search and play, Like this song,
  Play or pause, Next or Previous song, Set sleep timer. Ones starting music open the app and
  wait for the page; the rest run in the background. **Recognize and play:** a Shortcut
  recipe (`setup.md`) passes Shazam's match to Search and play.
- **Wake-up alarm** (Settings, experimental, AlarmKit): the alarm sound, once or on chosen
  weekdays; Play opens the app and plays a phone or smart playlist (Shuffle optional).
- **Icon quick actions:** Search, Resume, Shuffle liked songs, Mix for now.
- **Control Center and lock-screen controls:** play/pause, next, previous and like, in an
  extension shipped as a second IPA (`…-controls.ipa`; a free app slot, `setup.md`).

## Status and tests

- **VoiceOver:** every control has a spoken name and state; covers and icons are skipped; the
  mini player opens the player (previous and next as actions); the artwork offers Like;
  unplayable songs say why.
- Notices: no connection (reloads once back), "YouTube Music did not load" (retried three times,
  then Try again).
- **Settings:** account and sign-in, playback switches, Offline, Your library, Scrobbling,
  Account sync, Home, Library, lyrics, Tests and log.
- **Tests panel:** counters (songs, ads, background play, keep-alive, resumes, unmute fixes,
  watchdog, lock-screen presses, reloads), switches for ad removal, lock-screen controls,
  keep-alive and page-script updates, a phone-only log, and **Offline test** (the last six
  saves: whole, plays, Play).

## Accepted scope

- **Phase 1, core** (built): own screens in a plain style, library on the phone.
- **Phase 2, extras Akshat picked:** mixes, Spotify import, LRCLIB lyrics, SponsorBlock
  skips, ListenBrainz scrobbling (each approved; what they send: `CLAUDE.md`), stats, App
  Intents, quick actions, Control Center controls (built), and an Apple Watch remote (not
  built: `todo.md` section 6).
- **Phase 3, hardening** (built): page scripts updated from GitHub without a reinstall, checked
  by hash, and a daily CI check that ads stay removed and a song plays.

## Out

- CarPlay, iCloud sync and push: not open to a free Apple ID.
- Downloading in the background or without playing: the web player only streams.
- Crossfade (needs two players); sleep-timer fade and an equalizer (a web page's media volume
  is fixed, with no audio processing).
- A lock-screen like button: iOS shows it only for some players, unreliably.
- Playing on another device: the web player cannot hand its session over.
