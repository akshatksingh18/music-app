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
each benchmarked against leading music apps. This section is the roadmap. Each build is tested
in CI; it is staged (`setup.md` → Staging) only when Akshat asks or a batch ends.

- **Iterations 1–6 (built, builds 34–39):** benchmarked against Spotify's 2026 folders, queue
  picking, bulk editing and Mix playlists, Apple Music's pins and play counts, Replay and
  Wrapped, and Metrolist's speed; all of it is in `features.md`. Clean-ups (3, 6) shared the
  icon tile, Save as playlist, song find and sort and the is-by-artist check, and split
  `ItemActions`, `+Shortcuts` and `UpNext` into their own files.
- **Iterations 7–21 (built, builds 40–54):** history CSV export, Recently played sorts, month
  changes and first songs, Your week on Home, bulk picking, Downloads sorts, Discover, Recently
  liked and New finds mixes, queue Undo, artist ranks, Sound Status and Time Machine, playlist
  descriptions, adding at the top, Siri's mixes and top songs, new songs per period, Picture in
  Picture; clean-ups 9, 12, 15, 18 and 21 gave MadeForYou, ListActions, MusicIntentEntities
  and MiniPlayer their own files. Rejected: landscape player, Audio Twin, Prompted Playlist,
  Your Year as a Book, Listening Place, Friends playlist, widgets, Spotify's Messages, Jams,
  Mixing and Studio (no visual check, social, AI, location, app slots or no audio access).
- **Iterations 22–27 (built, builds 56–61):** benchmarked against Spotify's taste profile and
  Wrapped 2026 receipts, Metrolist, ArchiveTune 14–16, Apple Music and Qobuz. Keep plays private,
  Home section hiding, Share receipt, CSV playlist import and export, lyrics staying open, Don't
  suggest this song; clean-ups 24 and 27 shared the receipt link and the Hidden song row and
  trimmed the docs. Checks: a private list's plays miss Recently played and ListenBrainz; hide
  and show Home sections; share each receipt; export a playlist as CSV and import it back (and
  an Exportify CSV); mark a Discover song Don't suggest and see it leave, then Suggest again.
- **Iterations 28–33 (built, builds 62–68):** benchmarked against Apple Music Replay '26,
  Spotify Wrapped 2026, Metrolist 13.x, Marvis and Doppler (audio engines, AI and social
  features don't apply here). Your year's All time view (Siri's top songs too); Songs you skip
  in Stats (left before counting, 90 days); smart playlists (Library → +; rules over liked,
  played or all songs; in search, Siri and long press); iterations 30 and 33 were clean-up.
  Checks: All time card; skip one song three times and find it in Stats; make "Not played in
  30 days" from Liked songs, edit its rules, and say "Play <it> in Music App".
- **Iterations 34–36 (built, builds 69–71):** benchmarked against Apple Music in iOS 27
  (AI Siri, AutoMix and lyric translation need services or audio access), YouTube Music's Ask
  Music (AI), Pocket Casts 8.x, Qobuz's 2026 player, Spotify's weekly stats and Deezer's
  recommendation controls (most already here). Bookmarks (player menu; Library → Bookmarks; a
  song's menu plays from them), smart playlist Duplicate, and the full player's Next line
  names the two songs after it; iteration 36 was clean-up. Checks: bookmark a chorus and play
  it from Bookmarks and the song's menu; duplicate a smart playlist; queue three songs and
  read the Next lines.
- **Iterations 37–39 (built, builds 73–75):** benchmarked against Marvis Pro (custom views),
  Doppler, Namida and ArchiveTune, Apple Music wish lists and Spotify's library filters (most
  here or not possible). Smart playlist rules Title contains and Downloaded only; full-screen
  lyrics keep the screen on while playing; QR codes for songs, lists and artists; Share from
  a moment (player menu, bookmarks); iteration 39 was clean-up. Checks: a smart playlist of
  downloaded songs with "love" in the title; lyrics stay lit for a whole song; scan a QR code
  with another phone; open a shared bookmark at its time.
- **Iterations 40–42 (built, builds 76–78):** benchmarked against Amazon Music, Plexamp,
  Tidal and YouTube Music. Wake-up alarm (Settings, AlarmKit): once or on chosen weekdays; Play
  opens the app and plays a playlist, shuffled or not. Checks: set one two minutes ahead, lock
  the phone, tap Play; a weekday alarm rings the next weekday; Cancel removes it.
- **Iteration 43 (built, build 80):** benchmarked against Apple Music in iOS 27 and Spotify
  Wrapped 2026; built All time's Year by year (Time Machine). Skipped landscape (no visual
  check), widgets, AutoMix, social and Listening Age (no release years). Check: All time lists
  each year; tapping one opens it.
- **Iteration 44 (built, build 81):** Apple Music's artist-page Shuffle is here already; built
  Stats → Milestones (Replay's). Check: Milestones lists round numbers with their months.
- **Iteration 45:** clean-up only. **Iteration 46:** next feature batch.
- **Rejected:** a separate `ROADMAP.md` (this file is the roadmap); anything needing a new
  service without approval; the items under "Checked and not possible here".

## 5. Next candidates (ranked)

From a review of Spotify, Apple Music, YouTube Music and the open-source YouTube
Music clients against `features.md`.

- **No approval needed** (on the phone, or YouTube Music requests the app already makes):
  None ranked; the next feature batch researches new ones.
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
