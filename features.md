# Features

What the app does now, by area, and its accepted scope. How each part works: `architecture.md`.

## Playing

- Native Home, Search and Your Library over YouTube Music (spare account). Retap to reset.
  Laid out as Spotify: flat black tabs with their title and chips pinned, colour from covers, cards
  and browse tiles, teal for what is picked. The round picture at the top left, or a
  swipe right on any of the three, opens the **side drawer**: Your stats, What's new, Listening history, Downloads, Listen later, Bookmarks, Wake-up alarm,
  Hidden, Recently deleted and Settings. The mini player, a muted shade of the artwork, shows
  progress, plays, saves, picks the output, swipes to skip and holds a menu (Open queue, the
  song's options). **Create** (+ in the tab bar, or Library's +) makes a playlist or smart
  playlist, starts a **radio from up to four artists** with songs on the phone, or imports. **Options** (every ⋯, sort button and long press) come up from the bottom
  as a sheet: the cover and name, then full-width rows, the picked one ticked.
- **Ads removed** in four layers (`architecture.md`); switchable to compare.
- **Audio only:** the page's player uses its lowest video quality, since no video shows.
- **Speed** (player menu): 0.75–2×; Only for this song keeps a speed for that song alone (300
  kept); Pitch follows speed (kept) gives sped-up or slowed sound.
- **Repeat a part** (player ⋯): marks its start; the chip under the controls ends it, then the part
  plays over and over, teal on the bar, until stopped or another song plays.
- **Plays locked, in other apps or across app switches:** music stopped by the page or iOS plays
  again by itself; Akshat's pauses, calls and unplugging stay paused, and after a call only
  music that was playing resumes. Settings, each on by default: **Resume on reconnect**
  (headphones, Bluetooth or the car back within 10 minutes, nothing pressed, plays again; never
  the speaker or AirPlay); **Long mixes carry on** (tracks of 20+ minutes resume where left, the
  last 30 kept, starting over in the last minute; back 15 s, forward 30 s); **Skip non-music
  parts** (music videos skip SponsorBlock's `music_offtopic` parts as play reaches them, not
  seeked into; not downloads). Off by default: **Resume when the app opens** (the last song
  carries on by itself, unless something else is playing).
- **Lock screen and Control Center:** title, artist, artwork, play/pause, next, previous and
  scrubbing.
- **Full player**, full screen in the cover's colour (the arrow or a pull down, which it follows,
  closes it; the name at the top opens the list or artist playing): the
  last song at the place it was left and Play before anything plays (also from the lock screen and
  headphones, and after iOS closed the page in the background); source, title and artist links when
  available online. An album's songs show its cover. Artwork (double tap likes with heart and haptic; swipe left
  for next, right for the song before, their covers sliding in beside it, which the Previous button only reaches in the first three seconds), + to like (Edit or Undo), a bar that thickens while dragged,
  shuffle, previous, a round play/pause, next (previous and next, held, wind through the song, faster after two seconds), **sleep timer** (5–90 minutes, end of the song,
  after 3 or 5 songs or the phone list; while it runs, Add 10 minutes or One more song; Settings →
  Playback & lyrics can start it by itself for songs played in chosen night hours, off by default,
  and turning it off lasts that night), output picker, share, queue, a line while a sleep timer or
  private session is on. ⋯ holds the song's options, speed, car mode (large type, three big
  buttons, swipe to skip, screen kept awake) and private session. Scrolled down: the song and Play
  stay at the top over cards: Lyrics preview (Show lyrics opens them full screen), About the artist
  (picture, audience, Follow, bio; opens their page), Explore (their songs, mix and similar
  artists) and Related music (Show all: YouTube Music's Related tab).
- **Lists from the phone** (liked songs, phone playlists, saved lists) play like an app's own:
  Previous goes back a song (restarts after 3 s), Shuffle turns on (accent colour) and mixes the rest, off returns to the list's order after the song playing, for any queue (queue ⋯ → **Shuffle again**: another random order); Repeat all
  restarts it (a shuffled list in a new order each time round). Shuffles spread each artist's songs apart (none back to back unless one artist
  has most of the list). **Smart shuffle** (sparkles beside Shuffle on liked songs and phone
  playlists, kept): a suggested song after every three (radios of its first three songs, up
  to 30, none in the list); the queue marks them, + adds one, Repeat all skips them.
- **Downloads:** Download in a song's menu, on album and playlist pages, and in Liked songs and
  phone playlists (cancel or remove there). Downloads has Lists and Songs, ready counts, speed,
  the queue, why it waits, Pause and Resume (kept until resumed), Cancel all, Try again. Play follows the song filter and sort.
  Downloaded groups play local files even online. A hidden muted page fetches each song's whole
  file in about 1 s (⚡), else plays it at up to 16× (app open, online; counts a play); it waits
  for Wi-Fi (unless Downloads & storage allows mobile data) and 1 GB free. Lists download new
  songs and respect manual removals. **Smart downloads** keep On repeat. Keeping songs played
  to the end defaults off. Songs use CAF (repackaged WebM/Opus) with artwork and lyrics.
  Playback skips unplayable files.
  **Offline mode** (Settings, banner to undo) plays only downloads and pauses
  downloading; offline, lists play only downloaded songs (others dimmed). Storage shows list
  sizes, free space, and removes downloads unplayed in 90 days. A limit (500 MB–10 GB, 2 GB
  default) removes unliked, least recently played songs first; Remove download (song menu) or
  all (Settings).
- **Queue:** a sheet with the current song, then Next in queue (songs queued by hand;
  tap to play one and keep the others in order, clear with Undo, Sort: shuffle, title, artist, Albums together, length or
  reverse; ⋯ → Edit queue picks several to play next or remove; a song's menu → Remove from queue
  takes its artist's or album's), then the rest of the phone list or YouTube Music's queue (tap to
  jump). Every song there: swipe right for the top of the queue, left to remove it (Undo), drag
  its three bars to move it at once, hold it for its menu. At its end: Shuffle, Repeat (off, all,
  one), Timer, Tune and History. History shows the last twenty, newest first (tap to play next). Lengths and Ends at (only when every length is known); ⋯ → Save as playlist; **Set this queue aside** (switch back
  later, Undo). **Tune this radio** (Popular, Discover, Deep cuts, moods, genres) refills a
  radio after the song, which carries on. Queued songs and the
  list playing, named and marked on its page, survive closing the app (Resume carries on).
- **Every song's menu:** its plays and when last (90 days), play, play next, add to queue,
  radio, like, album, artist, link and QR. Queue notices open Queue. Add to playlist or the
  player’s check edits likes and lists together (New playlist, Cancel, Done, Undo). Hide or snooze holds Never
  play, Snooze, Don't suggest, Keep its plays private and Don't play its artist. Swipe right
  on a playlist or queue song: Play next or Add to queue.
- **Never play this song / Don't play an artist** (song or artist menu): skipped whenever it
  starts (radio, queue, mixes), left out of phone lists, history and playlist suggestions; a
  direct tap still plays it once. An artist matches by page or by name among a song's artists.
  **Snooze for 30 days** skips a song likewise until then. **Don't suggest this song** (up to
  500) or **<artist>** keeps it from Discover, Suggested songs and Smart shuffle; it still
  plays. Side drawer → Hidden lists these and private songs; swipe to undo.
- **Plays count after 30 s** (half a song under a minute): skips stay out of history, stats
  and mixes.
- **Private session** (player menu): songs played and searches stay out of history, stats,
  mixes and scrobbles; it ends six hours after the last song or when turned off. Keep plays
  private does this for a phone playlist's songs played from it (its More) or for one song
  (its menu; marked in the player and side drawer → Hidden).

## Lyrics

- LRCLIB's time-synced lines, else YouTube Music's plain text (marked not timed), else LRCLIB's;
  source shown. A preview card under the player follows the song; it opens them full screen on the
  cover's colour, with the bar, play, previous and next (screen kept on; the next song's follow).
- Sung lines are white, coming ones black, the sung one in the upper third; a tap jumps to a
  line. A song never shows the last one's.
- **Share lyrics** (full screen): up to five lines in a row (the sung one first) as a
  card with artwork, title and artist on a dark shade of its colour. The menu of a song,
  album, playlist or artist shares it as such a picture.
- **Song credits** (a song's menu, online): who performed, wrote and produced it, from YouTube Music.
- **Timing nudge** (timed lyrics, ⋯): earlier or later in quarter seconds, kept per song.
- **Other lyrics** (⋯, or the card when none were found): every version LRCLIB has for the title
  and artist, with its length, album and first lines. The one picked is kept for that song.
- **Wrong lyrics: hide them** (⋯): none show for that song; the card shows them again.
- **Pronunciation and Translation** (⋯ on the full-screen lyrics, kept): a second line
  under each line. Pronunciation spells other scripts in Latin letters:
  Hindi, Punjabi, Gujarati, Telugu and Kannada as people type them ("pyaar"), Japanese by its readings, the rest with
  iOS's transliteration. Translation: Apple's on-device, into the phone's language.
  Hide the original lines shows only that line.

## Finding music

- **Home:** All and YouTube Music's mood chips on top (Relax, Energize, Workout…): one picked
  shows Home's shelves for that mood, All or picked again Home comes back. Offline, Your
  downloads first (Play, Shuffle, the latest twelve, Show all); then eight tiles (lists played
  lately, then Liked songs, playlists, saved lists, artists; long press removes a played one,
  Undo), Made for you, Speed dial (nine songs gone back to lately, recent plays weighing more; tap plays with
  radio; whole rows of three; **Keep in Speed dial** in a song's menu holds it there, first; Edit reorders those), Pick of the day (a card in its cover's colour; a liked song a day, ones unplayed for 14 days first), Listen later
  (cards; Show all), Recently played, Your week, Your month (in a month's first week, last
  month's minutes, top artist and song; long press plays or shares), New from
  artists you follow (about a year of albums and singles; Show all: **What's new**, also in the side drawer,
  which counts the ones out since it was last open and lists them first), the account's shelves (song lists as
  rows, else cards; the further ones follow the first few) and Your playlists (pins first). Home & Library hides any (Show all) or
  reorders them. It reloads after 30 minutes or a sign-in change; signed out, asks to sign in.
- **Made for you** (coloured posters, each mix its own colour, name and tilted cover), from history: On repeat, a
  mix per top artist, Rediscover, a time-of-day mix (songs played around this hour in 30 days),
  Forgotten favourites (liked, unplayed in 30 days, not the 20 liked last, reordered daily), A
  year ago (to 5 years: this month's top songs then), Recently liked (newest 25), Discover
  (weekly: radios of three top songs, none played or liked; long press names them and offers New
  picks; a song's menu → Grow Discover from this leads with it), New finds (first heard in 30
  days). Long press: shuffle, queue or save.
- **Search** opens on mood and genre tiles; a tap on the pinned field brings the keyboard, Cancel and
  recents (results opened, with covers, then words typed). Keeps results across tabs. Exact tool names add
  shortcuts above local matches (downloads offline). Suggestions, removable recents (Privacy
  & history), moods, genres, song, album, artist, playlist and video filters. Deduplicate by ID.
  An artist result can be followed in the list. A pasted YouTube or YouTube Music link offers its
  song, album, playlist or artist instead.
- **Album and playlist pages:** artwork, artist link, year, length and your plays, download,
  save and ⋯, Shuffle, Play, the track list (up to 5,000; Find from 15 tracks, and in a playlist Sort: title, artist, album; it plays in that order, kept for each playlist; ⋯ → **Select songs**: play next, queue, add to a playlist, download or like the ones picked), the shelves
  under it. An album plays and downloads its own recordings, never the music videos' sound (songs
  already downloaded or liked as a video stay). Its menu anywhere: Play next and Add to queue for all (up to 500), Add songs to
  playlist (or a new one named after it), Like all songs.
- **Artist pages:** full-width photo, an About card (tap for the whole bio), Shuffle and Mix, Popular
  (five songs; All: the full list), albums, singles, videos, similar artists, your liked songs by them (Download,
  Shuffle, Show all), You play most, plays since, 30-day rank, and Follow (first in Library →
  Artists; feeds Home's new releases).
- **Show all** on shelves: YouTube Music's "More" page as cards or songs with Play all; a
  song shelf without one shows all its songs.
- An album, playlist or artist opens its page anywhere (radios and mixes play), faded in a dark
  shade of its artwork's colour, as phone playlists and Liked songs do; scrolled, its name and Play
  move to the bar.

## Library (on the phone)

- **All** lists playlists, albums and artists by recency, name or creator (your own first), pinned
  ones on top.
- **Go to the song playing:** in Liked songs, playlists and albums, a button in the bar while its
  row is out of sight.
- **E** marks explicit songs and albums; songs saved before the app read it, and Downloads, show none.
- **What is playing** has its name in teal in every list, card and Library row, song and list
  alike, also paused; its Home tile ends in moving bars. A list fully downloaded has the download mark.
- Filter by type or Downloaded; Playlists narrows to By you or By YouTube Music. List or three-column grid is remembered. Phone playlists show
  ready counts and a Downloaded filter. Offline check on phone playlists totals saved audio.
  Missing shows the gaps and queues just those songs, even offline. Cancel affects only
  requests from that check. Saved lists open offline, including partial lists.
- **Liked songs** (its row in Your Library opens the page): length, artist chips (3+ liked songs), search and sort (most or recently
  played too; kept); ⋯ has Select songs (as a playlist's Edit, ✕ ends it; remove unlikes, Undo),
  Share song list, Remove duplicates and Not played yet (no play in history or months).
- **The big play button** of a list, album or artist, and the one in its bar, is Pause while that
  list plays; paused, it carries on.
- **Continue:** liked songs or a phone playlist played part way shows Continue: <song> under
  Play until it ends.
- **Undo** (a white notice above the mini player or atop the player, 6 s): unliking, hiding, snoozing,
  removing a playlist's songs, deleting a playlist, and Next 10 s+ into a song not near its
  end (back to it, where it was, unskipped).
- **Phone playlists:** create, rename, reorder, remove, delete (asks; side drawer → Recently
  deleted restores it for 30 days, without its downloads), pin, sort in Library (your order,
  recently played or changed, name; kept; or downloaded only), duplicate, a description
  (searched, shared), four-artwork covers or a cover photo (More), new songs at the end or
  top, Edit to pick songs (play next, queue, move to top or bottom, add to another playlist,
  remove; Undo), length, find, sort (title, artist, most or recently played, your order; kept for each), song
  notes (swipe right → Note; shown under it, shared), Combine with another, Suggested songs
  (from its three newest; + adds, Refresh). More → Add songs I like here too (liked songs join
  it, not imports; unliking leaves them), Share song list, Remove duplicates (same song, or
  title and main artist; Undo), Insights (plays, minutes and most played songs in 90 days, its
  artists' shares, songs never played), Start playlist radio (new songs from the radios of up to
  four of its songs; picked songs in Edit start one too). Artist chips as in Liked songs. Home & Library can auto-like additions (off by default,
  excludes Save as playlist).
- **A playlist's page:** the find field waits above the cover (pull down). Chips add songs from a
  search, edit, sort and filter, and rename; ⋯ has the rest.
- **Smart playlists** (Library → +): liked, played or both with playlists, by artist, title
  words, downloaded only, played or not in 7/30/90 days, least plays, length, without
  songs skipped often, order and limit; kept
  current. Download, Edit, Duplicate, Save as playlist, Delete; long press plays; in search, Siri,
  backups.
- **Bookmarks**: the player's menu bookmarks the moment (one within 5 s replaces it; 200 kept)
  or shares a link from it; side drawer → Bookmarks plays each from there (swipe deletes, Undo;
  long press shares); a song's menu plays its bookmarks; backed up.
- **Listen later**: a song's, album's or playlist's menu saves it (300 kept); side drawer →
  Listen later, oldest first; a song leaves once played, a list once started; swipe removes; Play the
  songs; backed up.
- **Finding songs:** Library's search and Find in a list take words in any order across title,
  artist and album, without accents; when nothing matches, a letter or two wrong still finds it
  (words of 4+ letters). The Search tab does the same for the phone's songs when offline.
- **Search, folders, pins:** Library's search finds songs by words from their lyrics too (downloads'
  and picked ones: two words, or one of four letters), songs (liked, playlists, downloads, played
  lately), playlists, folders, saved albums and followed artists. A playlist's long press
  files it in a folder (rename or remove; its playlists stay; Play, Shuffle or Download its
  songs as one list, also on a long press, without private playlists). Up to 20 albums,
  playlists or artists pin as cards at the top (Pin to Library; a card's long press → Edit
  pins reorders or unpins). Saved albums sort by title or artist, followed artists by name or
  follow date; a played-most artist's long press plays your top songs by them.
  **Home & Library** hides Downloads, Your stats, Listen later or Bookmarks.
- **Plays** are kept 90 days for Recently played, stats, mixes and Resume (side drawer → Listening
  history lists them by day, with Find);
  Privacy & history exports CSV or clears plays, months and skips after confirmation.
- **Saved and account lists:** albums and playlists saved here, then the account's; artists
  played most and followed.
- **Your stats** (7, 30 or 90 days): minutes, plays, streak, artists, a bar per day, the
  listening clock (plays per hour; busiest weekday over 30 or 90 days), a **listening calendar**
  (13 weeks of days shaded by minutes; tap one to play, shuffle or save its songs), top songs and artists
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
- **Backup & restore** saves library JSON in Files or iCloud Drive.
  Restore only adds missing items and reads older files. **Automatic backup:**
  a daily copy in a folder picked once, made when the app goes to the background. A damaged
  entry drops alone; a damaged library file is kept aside, never just saved over; anything
  saved that is locked after a restart is read once the phone is unlocked; a failed save
  (phone full) is shown and tried again.

## Scrobbling and sync

- **ListenBrainz** (Account & sync, off until a token is set): a song counts once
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
  then Try again). A screen opened while YouTube Music is starting waits a few seconds for it.
- **Settings** (in the side drawer) has local search, Offline mode and Private session above
  eight groups. Search results use the same controls. About & diagnostics holds Tests and log.
- **Tests panel:** counters (songs, ads, background play, keep-alive, resumes, unmute fixes,
  watchdog, lock-screen presses, reloads), switches for ad removal, lock-screen controls,
  keep-alive and page-script updates, a phone-only log, and **Offline test** (the last six
  saves: whole, plays, Play).

## Scope

Native screens and local library, mixes, import, stats, Siri, controls and the services in
`CLAUDE.md` are implemented. Page scripts update by hash, with a daily playback and ad check.
Watch remote remains open (`todo.md` section 6).

## Out

- CarPlay, iCloud sync and push: not open to a free Apple ID.
- Downloading in the background or without playing: the web player only streams.
- Crossfade (needs two players); sleep-timer fade and an equalizer (a web page's media volume
  is fixed, with no audio processing).
- A lock-screen like button: iOS shows it only for some players, unreliably.
- Playing on another device: the web player cannot hand its session over.
