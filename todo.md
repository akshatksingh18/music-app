# To do

## Phase 0 gate: device checks (Akshat, on the phone)

Install the phase 0 IPA (setup.md), sign in with the spare Google account, then:

1. **No ads:** play about 30 songs across a few playlists and radios. Tests shows *Ads that
   still started* at 0, or every one ended muted and skipped. Compare once with Ad removal off to
   confirm ads normally appear.
2. **Plays while locked:** start a playlist, lock the phone and leave it 30+ minutes, including
   song changes; also switch to other apps. Passing: *Longest unbroken background play* passes
   30 min. Unplug headphones once (it should pause and stay paused). If it fails, repeat with
   *Silent keep-alive audio* off to see which layer matters.
3. **Lock-screen buttons:** play/pause, next, previous and scrubbing from the lock screen and
   Control Center, with artwork; next skips exactly one song. If they misbehave, turn off
   *App's own lock-screen controls* and try WebKit's.
4. **Sign-in:** the spare Google account signs in inside the app and stays signed in after the
   app is closed and reopened.

Report the counters and anything odd; a failed check gets a fix build first. The same checks
apply to build 5 (Settings → Tests and log).

## Phase 1: core app

Built in 0.5.0 (5) from the picks A, A, teal, dark (features.md). Still to do:

- **Akshat on the phone:** Home and Search load; tapping a song plays it with its radio; Play
  next / Add to queue songs play in order (also from the lock screen's next); liked songs and a
  local playlist play through; the player scrubber, shuffle and repeat work; Settings → page →
  sign-in still works. Report anything that does not.
- **Akshat on the phone (0.8.0):** lyrics fill in as sung and sung lines fade; the expand button
  shows them full screen; tapping a line jumps there; with Settings → Time-synced lyrics off,
  plain lyrics show. Import a Spotify export (or one playlist file) and check the playlists and
  the not-found list; search and sort liked songs; swipe right on a History row; Stats shows
  Your week; Home shows the time-of-day mix after a few days.
- **Akshat on the phone (0.13.0):** Settings → Tests and log → Offline test → Save played
  songs on (the page reloads); play two songs to the end without jumping; report "Page plays
  through", each song's line (Whole song or what went wrong, container, size) and whether
  "Play saved file" plays in airplane mode. Controls (only after WHOOP is removed, with the
  `-controls` IPA): add Music App's Play or Pause, Next, Previous and Like to Control Center
  and the lock screen and try each with the app playing and after closing it.
- **Akshat on the phone (0.12.0):** in a phone playlist press Previous (goes back a song),
  Shuffle (reshuffles the rest) and Repeat all (starts again at the end); skip a song within
  30 s and see it stay out of History; close the app mid-song and Resume from the mini player
  at that point; Home shows Jump back in and, signed out, the sign-in card; Save to Library on
  an album and find it in Library → Albums; search a liked song's name and see "In your
  library"; airplane mode shows the offline notice and the page recovers after it.
- **Akshat on the phone (0.11.0):** a phone playlist shows Suggested songs and + adds one;
  the lyrics timer nudges a song's lines and keeps it next time; a private session keeps a
  song out of History; swipe to remove a play; follow two artists and see their new releases
  on Home (pull to refresh).
- **Akshat on the phone (0.10.0):** choose Never play this song on a song in a radio and see
  it skipped; Library → Hidden songs unhides it; Settings → Automatic backup → choose an iCloud
  Drive folder and find "Music App library.json" there; pin and duplicate a playlist, sort and
  search inside one; swipe the mini player both ways; Stats shows the listening clock. Your
  0.9.0 library must still be there after installing over it.
- **Akshat on the phone (0.9.0):** say "Play my liked songs in Music App" to Siri (also with
  the app closed); in Shortcuts, Music App's actions are listed and Play playlist lists the
  phone playlists; long press the icon and try Resume and Shuffle liked songs; Settings → Your
  library → Back up to Files saves a file and Restore from a backup reports "already here";
  car mode's buttons and swipes work; double tap the artwork likes the song.
- **Akshat on the phone (0.6.0 features, in the same build):** an album, a playlist and an artist page open and play; Go to
  album / artist from a song's menu and the player; lyrics show for a well-known song; the
  sleep timer pauses (try End of this song); suggestions appear while typing; Your stats and
  Made for you fill in after some listening; Save as playlist from the queue.
- **Not built yet, from the mockups:**
  - "More" on card shelves (YouTube Music's "see all" pages) and paging past the first 50 or so
    tracks of a long playlist (playing it still plays all of it).
  - Reordering or removing songs in YouTube Music's own queue (only the app's queued songs);
    the page's queue has no reliable edit control on mobile.
  - "Keep playing similar songs" switch: the page's autoplay control on mobile is unverified.
  - Shuffle as an on/off state: it reshuffles once (the app's list in phone lists, else the
    page's own button).
  - Watch remote and home-screen widgets (phase 2): each extension takes an app slot of the
    three a free Apple ID allows on the phone (a second Apple ID does not add slots), and
    Sideloadly may strip Watch apps. The Control Center controls are built (0.13.0) for WHOOP's
    slot; a Watch app would need another slot or the paid Developer Program.

## Phase 2: extras (features.md)

- Built: mixes, Spotify import, synced lyrics, stats with weekly recap and streaks, App
  Intents, quick actions and Control Center controls. Left: the Watch remote (needs a Watch
  target and a free app slot).

## Offline listening (after the 0.13.0 test)

- If the test saves whole songs that play: an offline cache (liked and recently played songs
  saved as they play, a size limit, played when there is no connection). If the page sends
  WebM/Opus, repackage it for iOS first. If it plays through HLS, the page cannot hand the
  audio over and this stops.

## Phase 3: hardening

- Remote page-script updates from Akshat's GitHub with a pinned hash (approve the request).
- Scheduled CI check that ads stay removed and playback starts.
