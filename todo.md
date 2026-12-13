# To do

Open work, highest priority first. Install steps and the current build: `setup.md`. A failed
check gets a fix build before anything new.

## 1. Downloads (Akshat, on the phone)

- Download a single song from its menu, then an album and a playlist from their pages, then
  Liked songs: rows show waiting, then downloading, then downloaded; Library → Downloads shows
  progress and the speed reached (report it: 16×, 8×… or 1×).
- While downloading, the song playing on the main page keeps playing without stutter or
  pauses ("used on another device" counts as a failure), and its lock screen stays.
- Cancel all and a list's cancel stop the queue; going to the background pauses it with
  "Open the app to carry on downloading", and coming back carries on.
- Downloaded songs play in airplane mode, with their lyrics; songs not downloaded are dimmed.
- On mobile data, downloads wait for Wi-Fi until Settings → Offline allows mobile data.
- Like a new song after downloading Liked songs: it downloads by itself.
- Offline mode: the banner shows, only downloads play, Turn off brings streaming back.
- The log shows "Data saver: video set to the lowest quality" (or that the player has none).
- Quick app switch: with music playing, open the app switcher or another app for a second and
  come back; the music never stops (or "Music stopped as the app left; playing again" shows).
- Video: on a song with a music video, the player's Video button plays the video in place of the
  artwork in sync with the sound, sharper than before; off, closing the player or leaving the app
  goes back to artwork and lowest quality, and the music never pauses on any of these.
- See all on a Home shelf, a mood's shelf and an artist's Albums opens the full list (a grid of
  cards, or songs with Play all); a song shelf with more than four songs shows them all.
- VoiceOver: the mini player reads the song and opens the player, with next and previous as
  actions; the player reads the position, repeat and sleep timer; "…" menus say what they are for.
- A playlist of a few hundred songs lists all of them (they fill in after the first ones), and
  Download on it queues all of them.
- Online: Downloads → Play plays from the phone, Next and Previous step through the downloads,
  and the lock screen shows the song with working buttons; tapping a Home song returns to the page.
- Airplane mode: the banner's Downloads button opens them; a downloaded song tapped in Liked
  songs or Recently played plays, a list plays only its downloaded songs, and Next skips the rest.
- After a call or Siri, a saved song resumes; headphones out pause it.
- Settings → Offline: the storage limit and Remove all; a song's menu has Remove download.
- If the lock screen still shows WebKit's controls during a saved song, report it.

## 2. Feature checks (Akshat, on the phone, as he uses it)

- **Playing:** Home and Search load; a tapped song plays with its radio; Play next / Add to
  queue play in order (also from the lock screen's next); in a phone playlist Previous goes back
  a song, Shuffle reshuffles the rest and Repeat all starts again; a song skipped within 30 s
  stays out of Recently played; closing mid-song and tapping play on the mini player resumes there; the
  mini player swipes both ways; sleep timer (try End of this song); car mode; double tap likes.
- **Pages and menus:** an album, a playlist and an artist page open and play; Go to album /
  artist from a menu and the player; Save to Library on an album shows it in Library → Albums;
  Follow two artists and see their new releases on Home (pull to refresh); Never play this song
  skips it in a radio and Library → Hidden unhides it; Don't play an artist skips their songs
  (also "A feat. B"); a song's Add to playlist ticks its playlists and a tick takes it out; in
  airplane mode Home starts with Your downloads; Undo after unliking, removing a song from a
  playlist and deleting a playlist puts it back in place; Share lyrics makes a card of the lines
  picked (try a bright and a dark cover) and shares it to Photos or Messages; Keep On repeat
  downloaded (Settings → Offline) downloads the On repeat songs on Wi-Fi, and a song played a
  second time this month downloads too; with AirPods playing, put them in the case (it
  pauses) and take them out within 10 minutes (it plays again), also with the phone locked; play a phone playlist, queue a song, swipe the app away,
  reopen and tap Resume: the song carries on, the queued song comes next, then the playlist;
  sleep timer After 3 songs pauses at the end of the third, End of <list> at the list's last
  song; a song's menu starts with its play count; Downloads → Storage lists space per list and
  removes downloads not played in 90 days; "Play my downloads in Music App" in airplane mode;
  an album's menu: Play next, Add to queue, Add songs to playlist, Like all songs (each with a
  notice); Find on a long playlist; long-press the mini player for the song's menu; Forgotten
  favourites on Home; an artist page lists your liked songs by them; sleep timer Add 10 minutes
  and One more song; Stats → Top songs → Save as playlist; Remove duplicates and Share song
  list on a playlist and Liked songs; "Play my <artist> songs in Music App"; leave an hour-long
  mix halfway, play another song, then the mix again: it carries on (and shows −15/+30 s);
  play a playlist in order, stop part way, reopen it: Continue: <song>; sort Library's
  playlists; an artist's liked songs Download; Stats → Months (after a month changes); a
  playlist's Choose cover photo; Edit in a playlist, pick three songs, Add to queue and Remove
  (Undo); the player's Next line; Shuffle on a big playlist never plays one artist twice in a row; Stats → Your 2026 (Play top songs,
  Save, Share card); Liked songs → Not played yet lists songs never played in the app;
  lyrics Pronunciation on a Hindi or Punjabi song reads naturally, and Translation asks to
  download a language once, then shows each line in English; import Spotify's StreamingHistory
  files: Stats → Months and Your 2025 fill in, and a month's Play top songs plays; Smart
  shuffle on Liked songs puts a marked suggestion after every three songs, + likes it; the
  Recognize and play Shortcut (`setup.md`) plays a song heard nearby; a music video with a
  marked intro (Video view) starts after it, and the log says SponsorBlock skipped it;
  Settings → Scrobbling connects a ListenBrainz token and a finished song shows on the profile.
- **Lyrics:** fill in as sung, sung lines fade, tap jumps, expand goes full screen, the timer
  nudge is kept next time; with LRCLIB off in Settings, plain lyrics show.
- **Home and Search:** Jump back in and, signed out, the sign-in card; Made for you and the
  time-of-day mix fill in after a few days; suggestions while typing; a liked song's name shows
  "In your library"; airplane mode shows the offline notice and the page recovers after it.
- **Library:** Library's search finds a liked song, a playlist by its folder and a saved album;
  file two playlists in a new folder, rename it, remove it (they stay); pin an album and an
  artist (cards at the top); sort saved albums; in the queue, Edit, pick two and Play next;
  search and sort liked songs; pin, duplicate, sort and search a playlist; Suggested
  songs + adds one; swipe right on a playlist song (Play next); a private session keeps songs
  out of Recently played; Settings → Your library → Clear listening history; Stats shows Your week and the listening clock; Save as
  playlist from the queue; import a Spotify export (or one playlist file) and check the
  not-found list.
- **Siri and backup:** "Play my liked songs in Music App" (also with the app closed); Shortcuts
  lists Music App's actions and Play playlist lists the phone playlists; icon quick actions
  Resume and Shuffle liked songs; Back up to Files saves a file and Restore reports "already
  here"; Automatic backup to an iCloud Drive folder writes "Music App library.json".

## 3. Control Center controls

- After WHOOP is removed (FlowState replaces it), install the `-controls` IPA over the app, add
  Play or Pause, Next, Previous and Like to Control Center and the lock screen, and try each with
  the app playing and after closing it.

## 4. Build loop

Akshat's standing loop: batches of 5–8, every third iteration clean-up only (no new features),
each benchmarked against leading music apps. This section is the roadmap.

- **Iterations 1–6 (built, builds 34–39):** benchmarked against Spotify's 2026 folders, queue
  picking, bulk editing and Mix playlists, Apple Music's pins and play counts, Replay and
  Wrapped, and Metrolist's speed; all of it is in `features.md`. Clean-ups (3, 6) shared the
  icon tile, Save as playlist, song find and sort and the is-by-artist check, and split
  `ItemActions`, `+Shortcuts` and `UpNext` into their own files.
- **Iteration 7 (built, build 40):** Export listening history as CSV (Last.fm and Spotify
  data exports), Recently played sort for playlists and liked songs (Apple Music), each month's
  change on the month before in Stats, a Your week row on Home (Spotify's weekly recap).
- **Iteration 8 (built, build 41):** Select songs in Liked songs (Spotify's bulk editing;
  one `SongPickBar` with playlists' Edit), Downloaded only for Library's playlists (Spotify's
  filter), most and recently played sorts in Downloads, a Recently liked mix (Apple Music's
  Recently Added).
- **Iteration 9 (built, build 42):** clean-up only. One find field (`FindField`, with
  Clear everywhere) for Liked songs, playlists, Downloads and album pages; one Show all button;
  one ▲/▼ change label for Your week, months and Home.
- **Iteration 10 (built, build 43):** Discover, a weekly mix of songs new to Akshat
  (Spotify's Discover Weekly, from the radio requests already used); remove an artist's songs
  from the queue (YouTube Music's Ask Music queue edits); top 25 artists in Stats; the length
  of the queued songs, the phone list and Liked songs (Apple Music). Rejected: a landscape
  player (iOS 27 Apple Music; the app is portrait-only and has no visual check here).
- **Iteration 11 (built, build 45):** a mix card's long press (shuffle, queue, save, as
  Spotify's and Apple Music's cards), Undo after clearing the queue or removing an artist from
  it, followed artists by name, an artist's top songs from Library, and Liked songs' length.
- **Iteration 12 (clean-up, built, build 45):** shared Play next and Add to queue buttons
  for several songs, "1 song" instead of "1 songs" in counts, queue and length tests filed with
  their subjects.
- **Iteration 13 (built, build 46):** from Spotify Wrapped 2026: the top artist's share of
  plays (Sound Status) and 2 to 5 years ago cards (Time Machine); artists new to you per Stats
  period; the artist's 30-day rank on their page (Apple Music's artist pages); top songs from a
  Stats artist's long press. Rejected: Audio Twin, Prompted Playlist (social or AI).
- **Iteration 14 (built, build 47):** phone playlist descriptions (Spotify and Apple Music),
  shown under the name, copied by Duplicate, found by Library search and added to Share song
  list. YouTube Music's newest additions (custom covers, Speed dial pins) are already here.
- **Iteration 15 (clean-up, built, build 48):** Home's Made for you shelf and its cards in
  their own file (`MadeForYou`), mix cards default to their first song's artwork, and the
  shared list actions (picked songs, queue, save, an artist's top songs) in `ListActions`.
- **Iteration 16 (built, build 49):** from Spotify Wrapped 2026's Intro Track: each
  month's and year's first song (played from Stats); the top artist's share of a month and a
  year; from Metrolist 13.7: a phone playlist adds new songs at the top if asked. Rejected:
  Your Year as a Book, Listening Place (AI, location).
- **Iteration 17 (built, build 50):** Siri and Shortcuts catch up with Home and Stats
  (Apple Music's Siri requests in iOS 27): Play a mix adds Discover, Recently liked and A year
  ago; Play my top songs for the last 30 days, this month or this year; Your year's card adds
  the first song. Rejected: Friends playlist, landscape, widgets (social, no visual check,
  app slots).
- **Iteration 18 (clean-up, built, build 51):** one month name helper for Stats and Your
  year; Siri's playlists, artists, mixes and periods in their own file (`MusicIntentEntities`).
- **Iteration 19 (built, build 52):** new songs, as Spotify Wrapped counts discoveries:
  New songs per Stats period (play, shuffle, save), Your week's count, a New finds card on
  Home and in Siri's mixes.
- **Iteration 20 (building, build 53):** section 5's first candidate: Picture in Picture from
  the Video view (experimental; the quality stays up while it floats). Spotify's 2026 additions
  (Messages, Jams, Mixing, Studio) are social, AI or need audio access the page does not give.
- **Iteration 21:** clean-up only.
- **Rejected:** a separate `ROADMAP.md` (this file is the roadmap); anything needing a new
  service without approval; the items under "Checked and not possible here".

## 5. Next candidates (ranked)

From a review of Spotify, Apple Music, YouTube Music and the open-source YouTube
Music clients against `features.md`.

- **No approval needed** (on the phone, or YouTube Music requests the app already makes):
  1. Experimental: a wake-up alarm (AlarmKit) whose
     Open button plays a chosen playlist (the alarm sound itself cannot be a song).
- **Needs Akshat's approval** (a new network request or dependency): Last.fm scrobbling
  (an API key and secret in the app); the phase 3 items in section 7.
- **Checked and not possible here:** crossfade or AutoMix (one page player), loudness
  normalisation and EQ (fixed page volume), widgets, Live Activities and Watch (app slots),
  ShazamKit (its entitlement is not available to a free team, as far as reports show).

## 6. Not built (each blocked or waiting on a decision)

- Reordering or removing songs in YouTube Music's own queue: the page's queue has no reliable
  edit control on mobile (the app's own queued songs can be edited).
- "Keep playing similar songs" switch: the page's autoplay control on mobile is unverified.
- Shuffle as an on/off state: it reshuffles once (the app's list in phone lists, else the
  page's own button).
- Watch remote and home-screen widgets: each extension takes one of the three app slots a free
  Apple ID allows on the phone (a second Apple ID adds none) and Sideloadly may strip Watch apps;
  a Watch app needs another slot or the paid Developer Program.

## 7. Hardening

- Remote page-script updates from Akshat's GitHub with a pinned hash (approve the request).
- Scheduled CI check that ads stay removed and playback starts.
