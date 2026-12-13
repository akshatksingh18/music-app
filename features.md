# Features

What the app does now, by area, and its accepted scope. How each part works: `architecture.md`.

## Playing

- YouTube Music's mobile site runs in the app, signed in with a spare Google account, behind
  dark native screens with a teal accent: Home, Search and Library tabs and a mini player above
  the tab bar (progress line; swipe to skip; long-press for the song's menu; with nothing
  playing it resumes the last song where it stopped, from the start if within 8 s of the end).
- **Ads removed** in four layers (`architecture.md`), switchable for comparison.
- **Data saver:** the page's player is asked for its lowest video quality while no video shows.
- **Speed** (player menu): 0.75–2×, kept.
- **Video view:** the player's Video button shows the song's video in place of the artwork
  (about 480p; remembered; not over lyrics or downloads); a corner button tries Picture in
  Picture (experimental).
- **Plays locked, in other apps or across app switches:** undoes pauses and mutes the page
  did not ask for, keeps the app running with a silent loop, presses play when
  music stops on its own, and reopens the last song if iOS ends the page (not his pauses,
  calls or headphones out). **Resume on reconnect** (Settings, on by default): music paused by headphones, Bluetooth or the car going
  away plays again when they return within 10 minutes, unless he pressed play or pause
  between (never on the speaker or AirPlay). **Long mixes carry on** (Settings, on
  by default): a track of 20 minutes or more starts again where it was left (the last 30 kept;
  played to its last minute, it starts over); in such tracks the player shows back 15 s and
  forward 30 s. **Skip non-music parts** (Settings, on by default): music videos skip intros,
  talking and other parts SponsorBlock users marked as non-music (`music_offtopic`), as play
  runs into them; seeking into one plays it. Downloads are not skipped.
- **Lock screen and Control Center:** title, artist, artwork, play/pause, next, previous and
  scrubbing (WebKit's for the page; the app's own stay as a Tests comparison).
- **Full player:** playing-from, big artwork (double tap likes, with a heart flash and a light
  haptic), like, scrubber, shuffle, previous, play/pause, next, repeat (off, all, one), output
  picker, queue, next song (opens the queue), today's removed-ad count, sleep timer (15–90 minutes, end of the song, after 3 or 5 songs, or the end of the phone
  list playing; while it runs, Add 10 minutes or One more song), car
  mode (large type, three big buttons, swipe to skip, screen kept awake) and private session.
- **Lists from the phone** (liked songs, phone playlists, saved lists) play like an app's own:
  Previous goes back a song (restarts after 3 s in), Shuffle reshuffles the rest, Repeat all
  starts the list again. Their shuffles spread each artist's songs apart (none back to back
  unless one artist has most of the list). **Smart shuffle** (sparkles beside Shuffle on liked
  songs and phone playlists, kept): a shuffle mixes in a suggested song after every three
  (from the radios of its first three songs, up to 30, none in the list); the queue marks them, + adds one to the list, and Repeat all plays the list without them.
- **Downloads**, Spotify-style: Download in a song's menu, on an album or playlist page (and
  its menu), and beside Play and Shuffle in Liked songs and phone playlists. The button cancels
  while downloading and offers removal once done; rows mark downloaded and waiting songs. Library → Downloads shows the song downloading (progress,
  speed), how many wait, why it is paused, Cancel all and Try again for failed songs, and keeps
  the screen on. A hidden second page plays each song muted at up to 16×, so
  downloading needs the app open and online and counts a play on the account; it
  waits for Wi-Fi unless Settings → Offline allows mobile data, and for 1 GB free. Downloaded
  Liked songs and phone playlists stay in step: songs added later download too (a download
  removed by hand stays removed). **Smart downloads** (Settings → Offline, Keep On repeat
  downloaded): the songs played most in the last 30 days stay on the phone, and songs that join
  On repeat download too. Songs are WebM/Opus repackaged as CAF without re-encoding,
  with their artwork and lyrics (shown offline); downloads stay until removed. **Offline mode**
  (Settings → Offline, with a banner to turn it off) plays only downloads even with a
  connection and pauses downloading. Also keep songs played to the end (off by default;
  switching reloads the page) keeps those too, from what the page already received. Library →
  Downloads finds, sorts (recent, title, artist, album, most or recently played), plays and shuffles them, and its Storage page shows each downloaded list's space and the free space, and
  removes downloads not played in 90 days; Liked songs and phone playlists can show downloaded songs only. With no
  connection a downloaded song plays from the phone with the other downloads after it, a list
  plays only its downloaded songs, and songs that cannot play are dimmed; history, stats,
  Resume and the lock screen follow. A limit for kept songs (500 MB to 10 GB, 2 GB by default)
  removes those not liked first, least recently played first; Remove download in a song's menu
  and Remove all (Settings).
- **Queue:** the last five played (tap: play next), the song playing, the app's queued songs (reorder, remove, clear, shuffle; Edit picks several
  to play next or remove; a song's menu removes its artist's; Undo after Clear), then the rest of the phone list or YouTube Music's own queue (tap to jump), each with its length; Save as playlist. The queued songs
  and the phone list playing survive the app closing (Resume carries on with them, not the
  song's radio).
- **Every song's menu:** how often it played here and when last (the 90 days kept), play, play next, add to queue, start radio, like, add to playlist (with
  New playlist; a checkmark marks playlists that have it; tap to take it out), go to
  album, go to artist (or More by the artist), share (a YouTube Music link), Never play this song
  and Don't play (its first artist). Swipe right on a song in a playlist or the queue: Play next
  or Add to queue.
- **Never play this song / Don't play an artist** (song or artist menu): skipped whenever it
  starts (radio, YouTube Music's queue, mixes), left out of lists from the phone, history and
  playlist suggestions; tapping a song directly still plays it once. An artist matches by page or
  by name among a song's credited artists. Library → Hidden lists both; swipe to unhide.
  **Snooze for 30 days** skips a song the same way until then (Hidden lists it). **Don't
  suggest this song** (Spotify's "less of this"; up to 500) keeps it out of
  Discover, Suggested songs and Smart shuffle but lets it play; Hidden lists them.
- **Plays count after 30 s** (or half of a song shorter than a minute), as Spotify counts
  streams, so skips stay out of history, stats and mixes.
- **Private session** (player menu): songs played stay out of history, stats, mixes and
  scrobbles; it ends six hours after the last song or when turned off. A phone playlist's
  More → Keep plays private does this for its own songs played from it (Spotify's taste
  profile exclusion; the player, the playlist and its Library row say so).

## Lyrics

- In the full player, in place of the artwork (stays open until turned off): time-synced lines from LRCLIB, else YouTube
  Music's plain text (marked as not timed), else LRCLIB's plain text, with the source shown.
  Settings can turn LRCLIB off.
- Spotify-style: the line being sung fills in word by word (word stamps when present, else paced
  across the line) in the upper third, sung lines fade above it, tapping a line jumps there, and
  an expand button opens them full screen with play, previous and next.
- **Share lyrics** (also full screen): up to five lines in a row (the sung one first) as an
  image card with artwork, title and artist on a dark shade of the artwork's colour.
- **Timing nudge** (timer button on timed lyrics): earlier or later in quarter seconds, kept per
  song.
- **Pronunciation and Translation** (speech-bubble button on the lyrics, kept): a second line
  under each line. Pronunciation spells lines in other scripts in Latin letters: Hindi and
  Punjabi the way people type them ("pyaar"), Japanese by its readings, the rest with iOS's
  transliteration. Translation uses Apple's on-device translation into the phone's
  language; both work full screen.

## Finding music

- **Home:** offline, Your downloads comes first (Play, Shuffle, the latest twelve, See all);
  then Jump back in (up to six lists played lately, with Liked songs), Recently played, Your
  week, Made for you, New from artists you follow (about a year of albums and singles), the
  account's YouTube Music shelves (song lists as rows, the rest as cards) and Your playlists
  (pins first). Settings → Home hides any of these (hidden releases are not loaded; Show all). It
  reloads after 30 minutes or a sign-in change; a sign-in card shows when signed out.
- **Made for you,** made on the phone from history: On repeat, a mix per top artist, Rediscover,
  a time-of-day mix (songs played around this hour in 30 days), Forgotten favourites (liked,
  unplayed in 30 days, not the 20 liked last, reordered daily), A year ago (to 5 years: this
  month's top songs then), Recently liked (newest 25), Discover (weekly: radios of three top
  songs, none played or liked), New finds (first heard in 30 days). Long press: shuffle, queue
  or save.
- **Search:** suggestions while typing (searches, then songs, artists and lists), recent
  searches, moods and genres pages, "In your library" first (matching phone playlists and liked
  or played songs), then grouped results (top result with Play and Radio, songs, albums,
  playlists, artists, videos) and filters for songs, albums, artists and playlists.
- **Album and playlist pages:** artwork, artist link, year, length and your plays, Play, Shuffle and
  Download, the whole track list (a long playlist's later tracks fill in after the first ones,
  up to 5,000; tap a track to play the list from it; lists of 15 or more have Find, matching
  every word in title, artist or album), the shelves under it, and Save to Library (kept on the
  phone; the account is not changed). The menu of an album or playlist (on its page or in any
  list) also has Play next and Add to queue for all its songs (up to 500), Add songs to playlist (or
  a new one named after it) and Like all songs; a notice confirms each.
- **Artist pages:** photo, Shuffle and Mix, top five songs (All opens the full list), albums,
  singles, videos, similar artists, your liked songs by them (Download, Shuffle, Show all), You play most, plays since, rank over 30 days,
  and Follow (followed artists come first in
  Library → Artists and feed Home's new releases).
- **See all** on shelves (Home, moods, artist and album pages): YouTube Music's own "More" page
  as a grid of cards or songs with Play all; a song shelf without one shows all its songs.
- Tapping an album, playlist or artist anywhere opens its page; radios and mixes play.

## Library (on the phone)

- **Liked songs:** length, artist chips (3+ liked songs), search and sort (most or recently played too); its
  sort menu also has Select songs (as a playlist's Edit; remove unlikes with Undo), Share song list, Remove duplicates and Not played
  yet (songs with no play in history or any month, such as Spotify imports).
- **Continue:** liked songs or a phone playlist played part way shows Continue: <song>
  under Play until it ends.
- **Undo:** unliking, hiding, snoozing, taking songs out of a playlist and deleting one show Undo above the
  mini player for six seconds.
- **Phone playlists:** create, rename, reorder, remove, delete (asks), pin to top,
  sorted in Library by your order, recently played, recently changed or name (kept; or
  downloaded only), duplicate, a description (searched, shared), four-artwork covers or your
  own cover photo (More → Choose cover photo; in the library file), new songs at the end or top, Edit to pick several songs (play next, queue, add to another playlist,
  remove with Undo), length, find and sort inside (title, artist, most or recently played, or
  your order), Combine with another (new playlist), Suggested songs (radios of three of its newest songs, none in it or hidden; + adds one, Refresh).
  More → Share song list, Remove duplicates
  (later copies: the same song, or the same title by the same main artist; with Undo).
- **Search, folders, pins:** Library's search finds songs (liked, playlists, downloads, played
  lately), playlists and folders, saved albums and followed artists; a playlist's long press
  files it in a folder (rename or remove it; its playlists stay); up to six albums, playlists
  or artists pin as cards at the top (Pin to Library); saved albums sort by title or artist,
  followed artists by name or follow; a played-most artist's long press plays your top songs.
- **Plays** are kept 90 days for Recently played, stats, mixes and Resume (History page
  hidden); Settings → Your library → Export listening history shares them as CSV; Clear
  listening history clears them and the months (asks first).
- **Saved and account lists:** albums and playlists saved in the app, then the account's own;
  the artists played most and the ones followed.
- **Your stats:** minutes, plays, streak, artists, a bar per day, the listening clock (plays
  per hour; busiest weekday over 30 or 90 days), top songs and artists (Show all; top artist's share; long press: top songs), new artists and songs, albums for 7,
  30 or 90 days (play, shuffle or save the top 50 songs), and Your week (minutes
  against last week, top song and artist, new artists and songs, streak; also a Home row). **Months** keep
  listening past the 90 days: plays leaving the history fold into their month (plays, minutes,
  top 50 songs, top 20 artists, first song; in backups); each shows its change, top artist's
  share and first song, and plays it or its top songs. **Your
  year** adds a year's months up (minutes, plays, first song, top five songs and artists and the top one's share, biggest
  month; earlier years from a menu), plays or saves its top songs and shares a card image (with the first song).
  **Share receipt** (stats period, month or year menu): top ten songs with plays, then
  totals, as text (Wrapped 2026's Listening Receipts).
- **Import from Spotify** (Library → +): pick `YourLibrary.json` and the `Playlist…json` files
  of a Spotify account-data export; each song is found on YouTube Music by title and artist,
  liked songs join Liked songs and each playlist becomes a phone playlist. It runs on after the
  screen closes, shows progress, can be stopped (keeping what was found) and lists songs not
  found. **Listening history:** the export's `StreamingHistory…json` files (or the extended
  history's `Streaming_History_Audio…json`) fill Stats → Months and Your year with the years
  before the app (plays of 30 s or more, no podcasts; a second import replaces the months it
  covers); each month's ten most played songs are found on YouTube Music so its lists play.
  **CSV playlists** (same screen): Exportify's, another app's or this app's Export as CSV
  (Liked songs' sort menu, a playlist's More) each become a playlist named after the file; a
  `video_id` column picks that exact song.
- **Backup** (Settings → Your library): save likes, playlists, history and searches as a JSON
  file in Files or iCloud Drive, and restore one by adding what is missing (nothing is removed).
  **Automatic backup:** pick a folder once; a copy is saved there each day when the app goes to
  the background. Library files from older versions still read when fields are added.

## Scrobbling

- **ListenBrainz** (Settings → Scrobbling, off until a user token is connected): a song counts
  once half of it, or 4 minutes, has played (over 30 s), downloads included; it sends title,
  artist, album, length, start time and the YouTube Music link, plus Playing now. Not for
  private plays or hidden songs. Listens wait on the phone (up to 1,000) when there is no
  connection and go when the app comes back; Disconnect forgets the token and the waiting ones.

## Siri, Shortcuts and controls

- **Siri and Shortcuts:** Play liked songs (shuffled or not), Play a playlist (by name), Play a
  mix (Home's), Play my top songs (30 days, this month or year), Play my <artist> songs (liked;
  the 50 most liked artists), Play my downloads (also offline), Resume, Search and play, Like
  this song, Play or pause, Next song, Previous song and Set sleep timer. Those that start music
  open the app and wait for the page; the others work in the background ("Play my liked songs
  in Music App"). **Recognize and play:** a Shortcut recipe (`setup.md`) passes Shazam's match to
  Search and play.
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
- **Settings:** account, the page (to sign in), ad removal, keep-alive and lock-screen
  switches, non-music skips, Offline, library backup, Scrobbling, Home, LRCLIB, Tests and log.
- **Tests panel:** songs started, ad data removed, ads and how they ended, the longest
  background play, keep-alive state, resumes, unmute fixes, watchdog presses, page
  reloads and reopenings, lock-screen presses (app and WebKit), switches for ad removal, own
  lock-screen controls and keep-alive, and a log kept on the phone.
- **Offline test** (Tests → Offline test): each try at saving a song (newest six), whether the
  file is the whole song and plays in iOS, and Play saved file.

## Accepted scope

- **Phase 1, core** (built): own screens in a plain style, library on the phone. Mockups come
  first for screen changes, except where Akshat gives a free hand.
- **Phase 2, extras Akshat picked:** mixes, Spotify import, LRCLIB lyrics (approved:
  title, artist, album and length only), SponsorBlock skips (approved: a 4-character
  video ID hash prefix only), ListenBrainz scrobbling (approved), stats with a weekly recap and streaks, App Intents and
  quick actions, Control Center controls (all built), and an Apple Watch remote (not built: it needs
  an app slot; the Watch's Now Playing already works).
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
