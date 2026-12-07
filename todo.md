# To do

Open work, highest priority first. Install steps and the current build: `setup.md`. A failed
check gets a fix build before anything new.

## 1. Songs keep playing (Akshat, on the phone)

- With the current build, turn Settings → Tests and log → *Silent keep-alive audio* back on
  (the switch survives installs), play songs for a few minutes, then lock the phone: nothing
  pauses on its own. The log must not show "Lock screen (WebKit): pause" without a press.

## 2. Core checks (Akshat, on the phone)

Sign in with the spare Google account only, then report the Tests counters and anything odd:

1. **No ads:** play about 30 songs across a few playlists and radios. *Ads that still started*
   stays at 0, or every one ended muted and skipped. Compare once with Ad removal off.
2. **Plays while locked:** start a playlist, lock the phone 30+ minutes, including song changes
   and other apps. *Longest unbroken background play* passes 30 min. Unplug headphones once (it
   pauses and stays paused). If it fails, repeat with *Silent keep-alive audio* off.
3. **Lock-screen buttons:** play/pause, next, previous and scrubbing from the lock screen,
   Control Center and the Watch's Now Playing, with artwork; next skips exactly one song.
4. **Sign-in:** still signed in after closing and reopening the app.

## 3. Feature checks (Akshat, on the phone, as he uses it)

- **Playing:** Home and Search load; a tapped song plays with its radio; Play next / Add to
  queue play in order (also from the lock screen's next); in a phone playlist Previous goes back
  a song, Shuffle reshuffles the rest and Repeat all starts again; a song skipped within 30 s
  stays out of History; closing mid-song and tapping play on the mini player resumes there; the
  mini player swipes both ways; sleep timer (try End of this song); car mode; double tap likes.
- **Pages and menus:** an album, a playlist and an artist page open and play; Go to album /
  artist from a menu and the player; Save to Library on an album shows it in Library → Albums;
  Follow two artists and see their new releases on Home (pull to refresh); Never play this song
  skips it in a radio and Library → Hidden songs unhides it.
- **Lyrics:** fill in as sung, sung lines fade, tap jumps, expand goes full screen, the timer
  nudge is kept next time; with LRCLIB off in Settings, plain lyrics show.
- **Home and Search:** Jump back in and, signed out, the sign-in card; Made for you and the
  time-of-day mix fill in after a few days; suggestions while typing; a liked song's name shows
  "In your library"; airplane mode shows the offline notice and the page recovers after it.
- **Library:** search and sort liked songs; pin, duplicate, sort and search a playlist; Suggested
  songs + adds one; swipe right on History (Play next) and left (remove a play); a private
  session keeps songs out of History; Stats shows Your week and the listening clock; Save as
  playlist from the queue; import a Spotify export (or one playlist file) and check the
  not-found list.
- **Siri and backup:** "Play my liked songs in Music App" (also with the app closed); Shortcuts
  lists Music App's actions and Play playlist lists the phone playlists; icon quick actions
  Resume and Shuffle liked songs; Back up to Files saves a file and Restore reports "already
  here"; Automatic backup to an iCloud Drive folder writes "Music App library.json".

## 4. Offline listening

- **Test (Akshat):** Tests → Offline test → Save played songs on; play two songs to the end
  without jumping; report "Page plays through", each song's line and whether Play saved file
  plays in airplane mode.
- **Then:** if whole songs play, build an offline cache (liked and recently played songs saved as
  they play, a size limit, played with no connection); if the page sends WebM/Opus, repackage it
  for iOS first; if it plays through HLS, the page cannot hand the audio over and this stops.

## 5. Control Center controls

- After WHOOP is removed (FlowState replaces it), install the `-controls` IPA over the app, add
  Play or Pause, Next, Previous and Like to Control Center and the lock screen, and try each with
  the app playing and after closing it.

## 6. Not built (each blocked or waiting on a decision)

- "More" on card shelves (YouTube Music's "see all" pages) and paging past the first 50 or so
  tracks of a long playlist (playing it still plays all of it).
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
