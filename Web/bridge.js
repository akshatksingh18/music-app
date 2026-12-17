// Sends playback state to Swift and carries out Swift's commands (play, pause, next, previous,
// seek, shuffle, repeat). A next press plays the app's queued song first, when there is one. Commands go through YouTube's own Media Session handlers first, then the player-bar
// buttons, then the media element; a seek goes to YouTube's player itself (its Media Session
// handler may ignore it) and is set on the media element when it did not land. A lock-screen
// press can reach the page twice, through WebKit's own controls and through the app's; the
// second within DEDUPE_MS is dropped.
const MusicAppBridge = (() => {
  'use strict';
  const DEDUPE_MS = 800;
  // A seek is checked this long after it is asked for, and corrected when it is further off.
  const SEEK_CHECK_MS = 1500;
  const SEEK_TOLERANCE = 2;
  const GROUPS = {
    play: 'playpause', pause: 'playpause', toggle: 'playpause',
    nexttrack: 'next', next: 'next',
    previoustrack: 'previous', previous: 'previous',
    seekto: 'seek', seek: 'seek',
  };

  // Records the press and says whether it should run (false for a repeat of the same group).
  function claim(lastRun, action, now) {
    const group = GROUPS[action] || action;
    if (lastRun[group] !== undefined && now - lastRun[group] < DEDUPE_MS) return false;
    lastRun[group] = now;
    return true;
  }

  // Moves to `seconds` the first way the page offers: YouTube's player (`seekTo`), its Media
  // Session handler, then the media element. Returns the way used, or null.
  function seekTo(seconds, { player, handler, element }) {
    if (player && typeof player.seekTo === 'function') {
      try {
        player.seekTo(seconds, true);
        return 'player';
      } catch (_) { /* the next way */ }
    }
    if (typeof handler === 'function') {
      try {
        handler({ action: 'seekto', seekTime: seconds, fastSeek: false });
        return 'handler';
      } catch (_) { /* the next way */ }
    }
    if (element) {
      element.currentTime = seconds;
      return 'element';
    }
    return null;
  }

  // Whether a seek to `target` landed: the element is near it (playing on from there counts).
  function seekLanded(target, position) {
    return position >= target - SEEK_TOLERANCE && position <= target + SEEK_TOLERANCE + SEEK_CHECK_MS / 1000;
  }

  // Picks the largest artwork entry from Media Session metadata.
  function bestArtwork(artwork) {
    if (!artwork || !artwork.length) return null;
    let best = null;
    let bestSize = -1;
    for (const entry of artwork) {
      if (!entry || !entry.src) continue;
      const size = String(entry.sizes || '')
        .split(/\s+/)
        .map((pair) => parseInt(pair.split('x')[0], 10) || 0)
        .reduce((a, b) => Math.max(a, b), 0);
      if (size > bestSize) {
        best = entry.src;
        bestSize = size;
      }
    }
    return best;
  }

  // The key Swift uses to decide whether a state message is new (position aside).
  function stateKey(state) {
    return [state.title, state.artist, state.album, state.artwork, Math.round(state.duration),
      state.playing, state.adShowing, state.url, state.repeat, state.loggedIn].join('\u0001');
  }

  function install(win, api) {
    const doc = win.document;
    const handlers = {};
    const lastRun = {};
    const SessionClass = win.MediaSession;
    if (SessionClass && SessionClass.prototype.setActionHandler) {
      // A named function expression sees its own name, so the wrapper has a different one.
      const originalSetActionHandler = SessionClass.prototype.setActionHandler;
      SessionClass.prototype.setActionHandler = api.disguise(function setActionHandlerWatched(action, handler) {
        handlers[action] = handler;
        // WebKit calls the registered handler for its own lock-screen controls.
        const fromWebKit = typeof handler === 'function' ? function (details) {
          if (!claim(lastRun, action, Date.now())) return undefined;
          api.markUserIntent();
          api.event('remoteAction', action);
          if (action === 'nexttrack' && api.takeUpNext && api.takeUpNext()) return undefined;
          return handler.call(this, details);
        } : handler;
        return originalSetActionHandler.call(this, action, fromWebKit);
      }, originalSetActionHandler);
    }

    const media = () => {
      const all = Array.from(doc.querySelectorAll('video, audio'));
      return all.find((element) => !element.paused) || all.find((element) => element.src) || all[0] || null;
    };
    const player = () => doc.querySelector('#movie_player, .html5-video-player');
    const adShowing = () => {
      const element = player();
      return Boolean(element && (element.classList.contains('ad-showing') ||
        element.classList.contains('ad-interrupting')));
    };
    const click = (selectors) => {
      for (const selector of selectors) {
        const element = doc.querySelector(selector);
        if (element) {
          element.click();
          return true;
        }
      }
      return false;
    };
    const callHandler = (action, details) => {
      const handler = handlers[action];
      if (!handler) return false;
      try {
        handler(Object.assign({ action }, details || {}));
        return true;
      } catch (error) {
        api.log(`Handler ${action} failed: ${error}`);
        return false;
      }
    };

    let seekNumber = 0;
    const seek = (value) => {
      const target = Math.max(0, Number(value) || 0);
      const number = ++seekNumber;
      const way = seekTo(target, { player: player(), handler: handlers.seekto, element: media() });
      if (!way) {
        api.log('Seek: the page has no player');
        return;
      }
      win.setTimeout(() => {
        // A later seek checks itself.
        if (number !== seekNumber) return;
        const element = media();
        if (!element || seekLanded(target, element.currentTime || 0)) return;
        element.currentTime = target;
        api.log(`Seek by ${way} did not land; set on the media element`);
        send(true);
      }, SEEK_CHECK_MS);
    };

    api.command = (name, value) => {
      const element = media();
      // toggle resolves to play or pause, which claim the group themselves. The app's seeks all
      // run (two drags of the scrubber can come close together); they still mark the group, so
      // WebKit's copy of a lock-screen scrub is dropped.
      if (name !== 'toggle' && !claim(lastRun, name, Date.now()) && name !== 'seek') return;
      api.markUserIntent();
      switch (name) {
        case 'play':
          if (!callHandler('play') && element) element.play().catch(() => {});
          break;
        case 'pause':
          if (!callHandler('pause') && element) element.pause();
          break;
        case 'toggle':
          api.command(element && element.paused ? 'play' : 'pause');
          break;
        case 'next':
          if (api.takeUpNext && api.takeUpNext()) break;
          if (!callHandler('nexttrack')) click(['ytmusic-player-bar .next-button', '.next-button', '[aria-label="Next"]']);
          break;
        case 'previous':
          if (!callHandler('previoustrack')) click(['ytmusic-player-bar .previous-button', '.previous-button', '[aria-label="Previous"]']);
          break;
        case 'seek':
          seek(value);
          break;
        case 'shuffle':
          if (!click(['ytmusic-player-bar .shuffle', '.shuffle', '[aria-label="Shuffle"]'])) api.log('No shuffle button on the page');
          break;
        case 'repeat':
          if (!click(['ytmusic-player-bar .repeat', '.repeat', '[aria-label^="Repeat"]'])) api.log('No repeat button on the page');
          break;
        default:
          api.log(`Unknown command ${name}`);
      }
    };

    const snapshot = () => {
      const element = media();
      const session = win.navigator.mediaSession;
      const metadata = session && session.metadata;
      const duration = element && Number.isFinite(element.duration) ? element.duration : 0;
      return {
        type: 'state',
        title: (metadata && metadata.title) || '',
        artist: (metadata && metadata.artist) || '',
        album: (metadata && metadata.album) || '',
        artwork: bestArtwork(metadata && metadata.artwork),
        position: element ? element.currentTime || 0 : 0,
        duration,
        playing: Boolean(element && !element.paused && !element.ended),
        muted: Boolean(element && element.muted),
        adShowing: adShowing(),
        url: String(win.location && win.location.href || ''),
        repeat: repeatMode(doc.querySelector('ytmusic-player-bar .repeat, .repeat')),
        loggedIn: Boolean(api.loggedIn && api.loggedIn()),
      };
    };

    let lastKey = '';
    let lastSent = 0;
    const send = (force) => {
      const state = snapshot();
      const key = stateKey(state);
      const now = Date.now();
      // Changes go at once; position goes every 5 s while playing, for the lock screen's clock,
      // and at once after a seek lands, so the app's bar holds the new place.
      if (force || key !== lastKey || (state.playing && now - lastSent > 5000)) {
        lastKey = key;
        lastSent = now;
        api.post(state);
      }
    };
    api.sendState = () => send(true);

    for (const type of ['play', 'pause', 'ended', 'loadedmetadata', 'durationchange', 'seeked', 'emptied']) {
      doc.addEventListener(type, () => send(type === 'seeked'), true);
    }
    win.setInterval(() => send(false), 1000);
  }

  // The page's repeat button names its mode in its title ("Repeat off", "Repeat all", "Repeat one").
  function repeatMode(button) {
    const label = button ? String(button.getAttribute('title') || button.getAttribute('aria-label') || '') : '';
    if (/one/i.test(label)) return 'one';
    if (/all/i.test(label)) return 'all';
    return 'off';
  }

  return { DEDUPE_MS, SEEK_CHECK_MS, bestArtwork, stateKey, claim, seekTo, seekLanded, repeatMode, install };
})();

if (typeof window !== 'undefined' && window.__musicApp) {
  MusicAppBridge.install(window, window.__musicApp);
}
