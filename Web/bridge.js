// Sends playback state to Swift and carries out Swift's commands (play, pause, next, previous,
// seek). Commands go through YouTube's own Media Session handlers first, then the player-bar
// buttons, then the media element.
const MusicAppBridge = (() => {
  'use strict';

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
      state.playing, state.adShowing].join('\u0001');
  }

  function install(win, api) {
    const doc = win.document;
    const handlers = {};
    const SessionClass = win.MediaSession;
    if (SessionClass && SessionClass.prototype.setActionHandler) {
      const setActionHandler = SessionClass.prototype.setActionHandler;
      SessionClass.prototype.setActionHandler = api.disguise(function setActionHandler(action, handler) {
        handlers[action] = handler;
        return setActionHandler.call(this, action, handler);
      }, setActionHandler);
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

    api.command = (name, value) => {
      api.markUserIntent();
      const element = media();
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
          if (!callHandler('nexttrack')) click(['ytmusic-player-bar .next-button', '.next-button', '[aria-label="Next"]']);
          break;
        case 'previous':
          if (!callHandler('previoustrack')) click(['ytmusic-player-bar .previous-button', '.previous-button', '[aria-label="Previous"]']);
          break;
        case 'seek':
          if (!callHandler('seekto', { seekTime: Number(value) || 0 }) && element) element.currentTime = Number(value) || 0;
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
      };
    };

    let lastKey = '';
    let lastSent = 0;
    const send = (force) => {
      const state = snapshot();
      const key = stateKey(state);
      const now = Date.now();
      // Changes go at once; position goes every 5 s while playing, for the lock screen's clock.
      if (force || key !== lastKey || (state.playing && now - lastSent > 5000)) {
        lastKey = key;
        lastSent = now;
        api.post(state);
      }
    };
    api.sendState = () => send(true);

    for (const type of ['play', 'pause', 'ended', 'loadedmetadata', 'durationchange', 'seeked', 'emptied']) {
      doc.addEventListener(type, () => send(false), true);
    }
    win.setInterval(() => send(false), 1000);
  }

  return { bestArtwork, stateKey, install };
})();

if (typeof window !== 'undefined' && window.__musicApp) {
  MusicAppBridge.install(window, window.__musicApp);
}
