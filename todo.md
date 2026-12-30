# To do

Open work, highest priority first. Install steps and the current build: `setup.md`. A failed
check gets a fix build before anything new.

## Spotify's layout

Compare the phone with the Spotify app (look only).

- Scroll Home, Search, Your Library, a playlist, an album, Downloads and Stats to the end: the last
  row stops above the mini player, with no large gap. The page fades out behind the player.
- Tap just above the player and between its buttons: the first reaches the page, the second does
  nothing. Open the keyboard in Search: the player stays above it and the last result is reachable.
- Search opens on its tiles; the field brings the keyboard and recents; open a result, come back:
  it is first there. Its cross removes it, Cancel returns to the tiles.
- With the side drawer's swipe, shelves and chips still scroll, up and down too, and a pushed page still swipes back.
- Hold a song, card and playlist: the options sheet comes up without opening or playing it, and does
  not change height. Share, Add to playlist, Car mode and a sort each work from it.
- Play a song from an album: its cover, not a video picture, in the player, queue and lock screen.
- An album whose songs have videos (Daft Punk's Discovery): each song has the album's length and no video
  intro, streamed and downloaded; the next one follows by itself, also locked. Close the app
  mid-album and reopen: the album is named in the player and marked on its page, and Resume goes on.
- Lyrics ⋯ → Other lyrics: pick another version, reopen the app, go back to the usual one.
- Repeat a part with the phone locked for a few minutes.
- Paste a YouTube Music song and playlist link into Search: the song plays, the playlist opens.
- Create (+) opens and closes its card; New playlist opens the new playlist.
- A playlist, album, artist and Liked songs: big picture on top; scrolled, the name and Play sit in
  the bar, and back to the top they leave it. White text reads on yellow and green covers.
- Player, scrolled down: the slim bar, Lyrics preview, About the
  artist, Explore and Related music. Full-screen lyrics read on light and dark covers.
- Queue: drag the bars at once, up and down, also past the screen's edge; Shuffle, Repeat, Timer,
  Tune and History at its end.
- A playlist's chips: Add songs, Edit, Sort, Name & details; pull down for its find field.
- Close mid-song and reopen: the mini player shows the song's cover and "Resume · artist", also for
  a downloaded song after installing a new build over the old one.
- Shelves and chips slide to both screen edges and line up with the picture on the left. Speed dial
  fills the width. Pick of the day and Your week open; long press still shows the song's menu.
- Large text and VoiceOver on posters, the week card and Library's three shortcuts.

## Listening flows

Compare the phone with `mockups/listening-flows.html` and `mockups/shorter-paths.html`.

- Open the picture on all three tabs, each drawer page and Settings. Check both switches, all eight groups, search for
  headphones and mobile data, the backup pickers, sign-in and About & diagnostics → Tests
  and log. Cancel history and download removal dialogs and verify data stays intact.
- Check Save, Edit, Undo, Next and Queue on the mini player. Done should return to the
  original tab. Tap the current row for Now Playing, then try the album and artist links.
- Tap Search's field, switch tabs with results visible and try the eight
  tool names. Check that hiding Library shortcuts hides the matching tiles too.
- Verify tab retaps, back navigation, large text, VoiceOver, mini player swipes, default mixes
  after the tiles and preservation of a custom Home order.
- Search while offline and during a failed request. Change filters quickly. The latest results
  win, alternate recordings remain, private searches leave no history.
- Library All, grid, type filters, tools, pins and Downloaded. Try partial and complete lists,
  individual files and old album tags. Play a private downloaded list and check history.
- From the player, queue, Related and a search row, try +, check, add to two playlists, create,
  cancel, remove and Undo. Check automatic likes, collected likes, downloads and account sync.
- Play next and Add to queue show Open. Verify order, History, arrows, Edit, time, sleep,
  shuffle, repeat, queue switching, lyrics, sharing, Related and the player’s extra actions.
- Jump in a private downloaded playlist, relaunch and Resume. Check Previous, Repeat all,
  scrobbles and saved playback. Try a streaming playlist named Downloads and an offline bookmark.
- With only one private song and nothing hidden, open the side drawer → Hidden. Check Edit
  immediately after liking, Undo after hiding, and a song change while its menu is open.
- Queue the same song twice. Tap one copy. Sort or advance during a selection. Verify that
  stale positions cannot remove other songs and that the player preview agrees with Queue.
- Reconnect from Home and Library. Download a long playlist while its first page loads.
  Check the final count, filtered playback order and back navigation from a downloaded group.
- Offline check on a phone playlist with a filter active. Compare the saved duration with
  the whole playlist. Queue missing songs in airplane mode with another download waiting.
  Cancel just this batch, queue again, reconnect and watch the missing list empty.

## 1. Downloads (Akshat, on the phone)

- Download a song from its menu, then an album, a playlist and Liked songs: rows show
  waiting, downloading, downloaded; Library → Downloads shows ⚡ (whole file) or the speed.
  An album takes about 1 s a song, each with the right name and audio; report "not used" and
  "back in the queue" log lines. A song cancelled part way downloads whole again.
- While downloading, the song playing on the main page keeps playing without stutter or
  pauses ("used on another device" counts as a failure), and its lock screen stays.
- Cancel all and a list's cancel stop the queue; going to the background pauses it with
  "Open the app to carry on downloading", and coming back carries on.
- Downloaded songs play in airplane mode, with their lyrics; songs not downloaded are dimmed.
- On mobile data, downloads wait for Wi-Fi until Downloads & storage allows mobile data
  (Offline through build 185).
- Like a new song after downloading Liked songs: it downloads by itself.
- Offline mode: the banner shows, only downloads play, Turn off brings streaming back.
- The log shows "Data saver: video set to the lowest quality" (or that the player has none).
- Quick app switch: with music playing, open the app switcher or another app for a second and
  come back; the music never stops.
- Seeking: dragging the player's bar to a later point plays from there, on a song
  and on a downloaded song; a long mix's ±15/30 s buttons jump; the log shows no "did not land".
  The bar glides like the lock screen's and stays where it is let go, no jump back.
- Player: the player's bar and play button; lyrics light line by line;
  the player's buttons and cards when scrolled down; Library's grid view.
- Spotify look: soft black pages, teal accents and the round picture on each tab,
  the mini player, player fade and lyrics card take the song's colour and change with it
  (grey artwork: grey in the player); Home's All chip, eight tiles and mix cards; Search's white field;
  download, save and ⋯ on album and playlist pages; text stays readable on light artwork.
- See all on a Home shelf, a mood's shelf and an artist's Albums opens the full list (cards,
  or songs with Play all); a song shelf with more than four songs shows them all.
- VoiceOver: the mini player reads the song and opens the player (next and previous as
  actions); the player reads position, repeat and sleep timer; "…" buttons say what they do.
- A playlist of a few hundred songs lists all of them (they fill in after the first ones), and
  Download on it queues all of them.
- Online: Downloads → Play plays from the phone, Next and Previous step through them, and the
  lock screen shows the song with working buttons; tapping a Home song returns to the page.
- Airplane mode: the banner's Downloads button opens them; a downloaded song tapped in Liked
  songs or Recently played plays, a list plays only its downloaded songs, and Next skips the
  rest.
- After a call or Siri, a saved song resumes; headphones out pause it.
- Downloads & storage has the limit and Remove all. A song's menu has Remove download.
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
  songs (also "A feat. B"); Add to playlist shows membership and Done applies changes; in airplane mode Home starts with Your downloads; Undo after unliking, removing a
  playlist's song or deleting a playlist puts it back; Share lyrics makes a card of the lines
  picked (try a bright and a dark cover) and shares it to Photos or Messages; Keep On repeat
  downloaded (Downloads & storage) downloads the On repeat songs on Wi-Fi, and a song played a
  second time this month downloads too; AirPods in the case pause and out within 10 minutes
  play again, also locked; play a phone playlist, queue a song, swipe the app away, reopen and
  tap Resume: the song carries on, the queued song comes next, then the playlist; sleep timer
  After 3 songs pauses at the end of the third, End of <list> at the list's last song; a
  song's menu starts with its play count; Downloads → Storage lists space per list and removes
  downloads not played in 90 days; "Play my downloads in Encore" in airplane mode; an
  album's menu: Play next, Add to queue, Add songs to playlist, Like all songs (each with a
  notice); Find on a long playlist; long-press the mini player for the song's menu; Forgotten
  favourites on Home; an artist page lists your liked songs by them; sleep timer Add 10
  minutes and One more song; Stats → Top songs → Save as playlist; Remove duplicates and Share
  song list on a playlist and Liked songs; "Play my <artist> songs in Encore"; leave an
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
  music video with a marked intro starts after it, and the log says SponsorBlock
  skipped it. In Account & sync, connect ListenBrainz and check a finished song shows on
  the profile. With account sync on, a like, a new phone playlist and a saved album show
  in YouTube Music on the laptop within a minute, a laptop like reaches Liked songs within 5
  minutes (or Sync now), and the first catch-up's waiting count falls.
- **Lyrics:** each line lights as sung, sung lines fade, tap jumps, expand goes full screen, the
  timer nudge is kept next time; with LRCLIB off in Settings, plain lyrics show.
- **Home and Search:** Jump back in and, signed out, the sign-in card; Made for you and the
  time-of-day mix fill in after a few days; suggestions while typing; a liked song's name shows
  "In your library"; airplane mode shows the offline notice and the page recovers after it.
- **Library:** Library's search finds a liked song, a playlist by its folder and a saved
  album; file two playlists in a new folder, rename it, remove it (they stay); pin an album
  and an artist (cards at the top); sort saved albums; in the queue, Edit, pick two and Play
  next; search and sort liked songs; pin, duplicate, sort and search a playlist; Suggested
  songs + adds one; swipe right on a playlist song (Play next); a private session keeps songs
  out of Recently played; Privacy & history → Clear listening history; Stats shows Your
  week and the listening clock; Save as playlist from the queue; import a Spotify export (or
  one playlist file) and check the misses.
- **Siri and backup:** "Play my liked songs in Encore" (also with the app closed); Shortcuts
  lists Encore's actions and Play playlist lists the phone playlists; icon quick actions
  Resume and Shuffle liked songs; Back up to Files saves a file and Restore reports "already
  here"; Automatic backup to an iCloud Drive folder writes "Encore library.json".

## 3. Control Center controls

- After WHOOP is removed (FlowState replaces it), install the `-controls` IPA over the app,
  add Play or Pause, Next, Previous and Like to Control Center and the lock screen, and try
  each with the app playing and after closing it.

## 4. Additional phone checks

- **Queue:** in a YouTube Music list, swipe a song right (top of the queue) and left (removed, Undo
  brings it back), and drag its bars at once, with no hold. Each chip of Tune this radio changes the songs below.
- **Shuffle** turns teal, in the player and the queue alike, and off returns to the list's order.
- **Reopening:** pause mid-song, use other apps for an hour, reopen: the song, its place and the
  queue are there, and Play carries on, also from the lock screen.
- **Lyrics** open while songs change by themselves and by Next: always the song playing.
- **Repeat** steps through all, one and off in the player and the queue, for page songs and
  downloads. Repeat one with a song queued repeats, and Next goes to the queued one; Repeat all on
  an album starts it again.
- **Near misses:** a tap just beside any player, lyrics or list icon presses it; the lyrics timing
  buttons never jump the song.
- **Notifications** while music plays: iOS itself lowers music for a notification's sound; call
  banners should no longer interrupt it.
- **Swipe the player's artwork** left and right; scrolling and pulling the player down from the
  artwork still work, and an ad cannot be swiped away.
- Before anything plays, open the full player from the mini player: it shows the last song and its
  cover, and Play carries on.
- **Speed → Only for this song:** set 1.25× on one song. The next song plays at the usual speed, and
  the song keeps its own when it returns, also downloaded and on the lock screen's clock.
- **Start playlist radio** in a playlist's More, and from songs picked in Edit: new songs play, none
  from the list. Choose another song while it is being made: that song stays.
- **Resume when the app opens** (Settings → Playback & lyrics, off at first): close the app
  mid-song and reopen it; in airplane mode a downloaded song carries on at once; with a podcast playing in another app it stays quiet.
- **Listening calendar** in Your stats; Find with a typing mistake or two words in any order;
  Repeat all on a short shuffled playlist changes order each round.
- **Bedtime sleep timer** (Settings → Playback & lyrics): turn it on with hours that include now, play a
  song: a notice gives the pause time. Turn the timer off: it stays off with the next song.
- **Insights** in a playlist's More; its artist chips narrow the list and Play plays only those.
  A playlist that keeps its plays private also does when played from Insights.
- **Share as picture** in a song's, album's, playlist's, artist's and Liked songs' menu, to Photos and to Messages.
- **Hide the original lines** in the lyrics' speech-bubble menu, with Pronunciation, also full screen.
- A smart playlist with a length and Leave out songs I skip often.
- In the queue's Edit, tapping a song's name picks it, and tapping again unpicks it.

- Verify speed and pitch, CSV history export, playlist descriptions, Siri mixes and Picture in Picture.
- Check private playlists, Home section hiding, CSV round trips and Don't suggest / Suggest again.
- Skip a song three times and find it in Stats. Play a smart playlist by Siri, bookmark a
  chorus, check lit lyrics and a shared QR code, and test an alarm while locked.
- All time lists each year. New picks gives other songs. Check Ends at, queue sort and Undo,
  collecting likes and removing a Jump back in entry with Undo.
- A marked artist leaves Discover. Listen later clears after play. Check playlist auto-likes,
  busiest days, monthly top songs and source lists. Verify album tint, artist bio, Recently
  deleted, pins, quiz, Related, radio tuning, Home order, Speed dial, Your month, private
  searches, Discover seed, daily pick and M3U import.
- Switch between queues, undo a skip at the same position, check private plays and remove
  a queued album after sorting by album.

Outside scope: landscape player, Audio Twin, Prompted Playlist, Your Year as a Book, Listening
Place, Friends playlist, Spotify Messages, Jams, Mixing and Studio. This file owns the roadmap.

## 5. Next candidates (ranked)

From a review of Spotify, Apple Music, YouTube Music and the open-source YouTube
Music clients against `features.md`.

- **Needs Akshat's approval** (a new network request or dependency): Last.fm scrobbling (an
  API key and secret in the app).
- **Checked and not possible here:** crossfade, loudness and EQ (`features.md` → Out),
  widgets, Live Activities and Watch (app slots), ShazamKit (its entitlement is not available
  to a free team, as far as reports show).

## 6. Not built (each blocked or waiting on a decision)

- "Keep playing similar songs" switch: the page's autoplay control on mobile is unverified.
- Watch remote and home-screen widgets: each extension takes one of the three app slots a free
  Apple ID allows on the phone (a second Apple ID adds none) and Sideloadly may strip Watch
  apps; a Watch app needs another slot or the paid Developer Program. The Watch's Now Playing
  already works.

## 7. Android

- On the phone: install, a song that plays (never tested), sign-in with the spare account, an hour locked, lock-screen and headphone
  buttons, restoring the iPhone's backup.
- Still only on the iPhone: downloads and offline, SponsorBlock, scrobbling, account sync, smart
  playlists, Spotify import, bookmarks, snooze, repeat a part, car mode, wake-up alarm, lyrics
  sharing and picking, playlist folders, covers and notes, What's new, month and year reviews, the
  radio from several chosen artists, tuning, home-screen and Quick Settings controls.
