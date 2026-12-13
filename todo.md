# To do

Open work, highest priority first. Install steps and the current build: `setup.md`. A failed
check gets a fix build before anything new.

## 1. Downloads (Akshat, on the phone)

- Download a song from its menu, then an album, a playlist and Liked songs: rows show
  waiting, downloading, downloaded; Library → Downloads shows progress and the speed reached
  (report it: 16×, 8×… or 1×).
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
- Video: on a song with a music video, the Video button plays the video in place of the artwork
  in sync with the sound; off, closing the player or leaving the app goes back to artwork and
  lowest quality, and the music never pauses on any of these.
- See all on a Home shelf, a mood's shelf and an artist's Albums opens the full list (cards,
  or songs with Play all); a song shelf with more than four songs shows them all.
- VoiceOver: the mini player reads the song and opens the player (next and previous as
  actions); the player reads position, repeat and sleep timer; "…" menus say what they do.
- A playlist of a few hundred songs lists all of them (they fill in after the first ones), and
  Download on it queues all of them.
- Online: Downloads → Play plays from the phone, Next and Previous step through them, and the
  lock screen shows the song with working buttons; tapping a Home song returns to the page.
- Airplane mode: the banner's Downloads button opens them; a downloaded song tapped in Liked
  songs or Recently played plays, a list plays only its downloaded songs, and Next skips the
  rest.
- After a call or Siri, a saved song resumes; headphones out pause it.
- Settings → Offline: the storage limit and Remove all; a song's menu has Remove download.
- If the lock screen still shows WebKit's controls during a saved song, report it.

## 2. Feature checks (Akshat, on the phone, as he uses it)

- **Playing:** Home and Search load; a tapped song plays with its radio; Play next / Add to
  queue play in order (also from the lock screen's next); in a phone playlist Previous goes
  back a song, Shuffle reshuffles the rest, Repeat all restarts; a song skipped within 30 s
  stays out of Recently played; closing mid-song, then play on the mini player resumes there;
  the mini player swipes both ways; sleep timer (try End of this song); car mode; double tap
  likes.
- **Pages and menus:** an album, a playlist and an artist page open and play; Go to album /
  artist from a menu and the player; Save to Library on an album shows it in Library → Albums;
  Follow two artists and see their new releases on Home (pull to refresh); Never play this
  song skips it in a radio and Library → Hidden unhides it; Don't play an artist skips their
  songs (also "A feat. B"); a song's Add to playlist ticks its playlists and a tick takes it
  out; in airplane mode Home starts with Your downloads; Undo after unliking, removing a
  playlist's song or deleting a playlist puts it back; Share lyrics makes a card of the lines
  picked (try a bright and a dark cover) and shares it to Photos or Messages; Keep On repeat
  downloaded (Settings → Offline) downloads the On repeat songs on Wi-Fi, and a song played a
  second time this month downloads too; AirPods in the case pause and out within 10 minutes
  play again, also locked; play a phone playlist, queue a song, swipe the app away, reopen and
  tap Resume: the song carries on, the queued song comes next, then the playlist; sleep timer
  After 3 songs pauses at the end of the third, End of <list> at the list's last song; a
  song's menu starts with its play count; Downloads → Storage lists space per list and removes
  downloads not played in 90 days; "Play my downloads in Music App" in airplane mode; an
  album's menu: Play next, Add to queue, Add songs to playlist, Like all songs (each with a
  notice); Find on a long playlist; long-press the mini player for the song's menu; Forgotten
  favourites on Home; an artist page lists your liked songs by them; sleep timer Add 10
  minutes and One more song; Stats → Top songs → Save as playlist; Remove duplicates and Share
  song list on a playlist and Liked songs; "Play my <artist> songs in Music App"; leave an
  hour-long mix halfway, play another song, then the mix again: it carries on (and shows
  −15/+30 s); play a playlist in order, stop part way, reopen it: Continue: <song>; sort
  Library's playlists; an artist's liked songs Download; Stats → Months (after a month
  changes); a playlist's Choose cover photo; Edit in a playlist, pick three songs, Add to
  queue and Remove (Undo); the player's Next line; Shuffle on a big playlist never plays one
  artist twice in a row; Stats → Your 2026 (Play top songs, Save, Share card); Liked songs →
  Not played yet; lyrics Pronunciation on a Hindi or Punjabi song reads naturally, and
  Translation asks to download a language once, then shows each line in English; import
  Spotify's StreamingHistory files: Stats → Months and Your 2025 fill in, and a month's Play
  top songs plays; Smart shuffle on Liked songs puts a marked suggestion after every three
  songs, + likes it; the Recognize and play Shortcut (`setup.md`) plays a song heard nearby; a
  music video with a marked intro (Video view) starts after it, and the log says SponsorBlock
  skipped it; Settings → Scrobbling connects a ListenBrainz token and a finished song shows on
  the profile.
- **Lyrics:** fill in as sung, sung lines fade, tap jumps, expand goes full screen, the timer
  nudge is kept next time; with LRCLIB off in Settings, plain lyrics show.
- **Home and Search:** Jump back in and, signed out, the sign-in card; Made for you and the
  time-of-day mix fill in after a few days; suggestions while typing; a liked song's name shows
  "In your library"; airplane mode shows the offline notice and the page recovers after it.
- **Library:** Library's search finds a liked song, a playlist by its folder and a saved
  album; file two playlists in a new folder, rename it, remove it (they stay); pin an album
  and an artist (cards at the top); sort saved albums; in the queue, Edit, pick two and Play
  next; search and sort liked songs; pin, duplicate, sort and search a playlist; Suggested
  songs + adds one; swipe right on a playlist song (Play next); a private session keeps songs
  out of Recently played; Settings → Your library → Clear listening history; Stats shows Your
  week and the listening clock; Save as playlist from the queue; import a Spotify export (or
  one playlist file) and check the misses.
- **Siri and backup:** "Play my liked songs in Music App" (also with the app closed); Shortcuts
  lists Music App's actions and Play playlist lists the phone playlists; icon quick actions
  Resume and Shuffle liked songs; Back up to Files saves a file and Restore reports "already
  here"; Automatic backup to an iCloud Drive folder writes "Music App library.json".

## 3. Control Center controls

- After WHOOP is removed (FlowState replaces it), install the `-controls` IPA over the app,
  add Play or Pause, Next, Previous and Like to Control Center and the lock screen, and try
  each with the app playing and after closing it.

## 4. Build loop

Akshat's standing loop, every third iteration clean-up only, now hardening rather than
features (Akshat's choice): section 7's items. New features wait for what Akshat finds using
the app. This section is the roadmap; builds are tested in CI and staged (`setup.md` →
Staging) at each clean-up.

- **Iterations 1–21 (built, builds 34–54):** benchmarked against Spotify, Apple Music and
  Metrolist: folders, queue picking, bulk editing, pins, play counts, Replay, speed, history
  CSV export, Recently played sorts, month changes, Your week on Home, Discover, Recently
  liked and New finds, queue Undo, artist ranks, playlist descriptions, Siri's mixes, Picture
  in Picture; clean-ups split files out. Rejected: landscape player, Audio Twin, Prompted
  Playlist, Your Year as a Book, Listening Place, Friends playlist, widgets, Spotify's
  Messages, Jams, Mixing and Studio (no visual check, social, AI, location, app slots or no
  audio access).
- **Iterations 22–27 (built, builds 56–61):** benchmarked against Spotify, Metrolist,
  ArchiveTune, Apple Music and Qobuz. Keep plays private, Home section hiding, Share receipt,
  CSV playlist import and export, lyrics staying open, Don't suggest this song. Checks: a
  private list's plays miss Recently played; hide Home sections; CSV out and back in; Don't
  suggest a Discover song, then Suggest again.
- **Iterations 28–42 (built, builds 62–78):** benchmarked against Apple Music, Spotify,
  YouTube Music, Marvis, Doppler, Metrolist, Namida, ArchiveTune, Pocket Casts, Qobuz, Deezer,
  Amazon Music, Plexamp and Tidal. All time, Songs you skip, smart playlists (Title contains,
  Downloaded only, Duplicate), Bookmarks, the Next line, lit lyrics, QR codes, Share from a
  moment, Wake-up alarm. Checks: skip a song three times and find it in Stats; a smart
  playlist plays by Siri; bookmark a chorus and play it; lyrics stay lit; scan a QR code; an
  alarm two minutes ahead rings while locked.
- **Iterations 43–54 (built, builds 80–91):** benchmarked against Apple Music in iOS 27,
  Spotify, Deezer, Metrolist, Plexamp, YouTube Music, Pocket Casts, Qobuz and Tidal. Year by
  year, Milestones, Pitch follows speed, Discover's New picks, the queue's Ends at and Sort,
  Add songs I like here too, Remove from Jump back in. Checks: All time lists each year; 1.25×
  sounds higher; New picks gives other songs; Ends at matches; sort, then Undo; a liked song
  joins the playlist; Remove, then Undo.
- **Iterations 55–98 (built, builds 92–135):** benchmarked against Deezer, Amazon Music,
  SoundCloud, Tripod, Castro, Apple Music, Spotify, Pocket Casts, Tidal, Doppler, Symfonium,
  Plexamp, Qobuz and YouTube Music. Don't suggest <artist>, Listen later, song notes, play a
  folder, Like songs you add to playlists, Move to top or bottom, Settings → Library, busiest
  day, top song month by month, Played from most, artist cards, artwork-tinted pages, artist
  bio, Recently deleted, 20 pins with Edit pins, listening quiz, Related, radio tuning, Home
  order, Speed dial, Your month, Remember searches, Grow Discover, Pick of the day, M3U
  import, a second queue, Undo a skip, private songs, queue albums. Checks: a marked artist
  leaves Discover; Listen later clears once played; an added song is liked; Months shows
  busiest days; Your year charts its top song; a playlist played from shows in Your stats; an
  album page is tinted; delete a playlist, then Restore; reorder pins; take the quiz; open
  Related; tune a radio to Deep cuts; move Made for you to Home's top; Speed dial leads with
  this week's songs; Your month shows on the 1st; Remember searches off keeps no recent; Grow
  Discover names its song first; Pick of the day stays all day; an .m3u8 file imports; set a
  queue aside, queue others, switch back; skip midway, Undo, it carries on there and is not in
  Songs you skip; a private song played 30 s+ misses Recently played; queue two albums, Albums
  together, remove one. Clean-ups every third from 66 to 99 (builds 103–136), the last staged.
- **Hardening from 100 (builds 137–151):** a damaged library file is kept aside, never saved
  over; every kept list (library, downloads, saves, up-next, queues, scrobbles, long-song
  places, downloaded lists) drops a damaged entry alone; files no download or save owns are
  removed; the library saves off the main thread; the three files near 500 lines are split;
  the catalogue skips rows nothing can open; song menus keep hiding and queue removals one
  submenu deep. Lists stay capped except Akshat's own; no file is past 450 lines. No phone
  checks. **115:** hardening (load retries); 116 hardening; 117 clean-up.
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
  Apple ID allows on the phone (a second Apple ID adds none) and Sideloadly may strip Watch
  apps; a Watch app needs another slot or the paid Developer Program. The Watch's Now Playing
  already works.

## 7. Hardening

In order; the first two need Akshat's approval (a new network request or CI service).

- Remote page-script updates from Akshat's GitHub with a pinned hash (approve the request).
- Scheduled CI check that ads stay removed and playback starts.
- A page that fails to load while online retries by itself (5 s, 30 s, 2 min, then the
  notice); now only a returning connection or Try again reloads it.
- A page that keeps crashing reloads at most three times in five minutes, then waits for Try
  again (now every crash reloads, which can loop and drain the battery).
