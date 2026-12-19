// Shared namespace for the page scripts: the message channel to Swift and a helper that keeps
// wrapped functions looking native. Injected first, at document start, in the page world.
(() => {
  'use strict';
  const win = typeof window !== 'undefined' ? window : globalThis;
  if (win.__musicApp) return;

  const handlers = win.webkit && win.webkit.messageHandlers;
  const channel = handlers && handlers.musicApp;

  // Wrapped functions report the original's source text, so the page cannot spot a wrapper.
  const nativeToString = Function.prototype.toString;
  const originals = new WeakMap();
  const toString = function toString() {
    return nativeToString.call(originals.get(this) || this);
  };
  originals.set(toString, nativeToString);
  Function.prototype.toString = toString;

  const api = {
    config: win.__musicAppConfig || {},
    background: false,
    adMuting: false,
    userIntentUntil: 0,
    post(message) {
      try {
        if (channel) channel.postMessage(message);
      } catch (_) {
        // The channel is gone while the page unloads; nothing to report to.
      }
    },
    event(name, detail) {
      api.post({ type: 'event', name, detail: detail === undefined ? null : detail });
    },
    log(text) {
      api.post({ type: 'log', text: String(text) });
    },
    disguise(wrapper, original) {
      originals.set(wrapper, original);
      return wrapper;
    },
    // A tap in the page or a command from Swift counts as the user's own pause or mute.
    markUserIntent() {
      api.userIntentUntil = Date.now() + 1500;
    },
    hasUserIntent() {
      return Date.now() < api.userIntentUntil;
    },
    setBackground(value) {
      api.background = Boolean(value);
      // background.js undoes a pause WebKit made just before this message arrived.
      if (api.background && typeof api.resumeRecentPause === 'function') api.resumeRecentPause();
    },
  };

  Object.defineProperty(win, '__musicApp', { value: api, enumerable: false, configurable: false });

  // The song the page is on, from its address. The download page also asks the player: YouTube
  // Music closes its player view in a small window, and the address then names no song. The last
  // ID the address gave holds until the player loads another song.
  const doc = win.document;
  let named = { id: null, player: null };
  const addressSong = () => {
    const match = /[?&]v=([^&#]+)/.exec(String((win.location && win.location.href) || ''));
    return match ? decodeURIComponent(match[1]) : null;
  };
  const playerSong = () => {
    const player = doc && doc.querySelector ? doc.querySelector('#movie_player') : null;
    if (!player || typeof player.getVideoData !== 'function') return null;
    if (player.classList.contains('ad-showing') || player.classList.contains('ad-interrupting')) return null;
    try {
      const data = player.getVideoData();
      return (data && data.video_id) || null;
    } catch (_) {
      return null;
    }
  };
  api.songId = () => {
    const address = addressSong();
    if (!api.config.downloader) return address;
    const player = playerSong();
    if (address) {
      named = { id: address, player };
      return address;
    }
    if (named.id && !named.player) named.player = player;
    return !named.id || (player && player !== named.player) ? player : named.id;
  };
  // The page's address for Swift, always naming the song on the download page.
  api.songURL = () => {
    const href = String((win.location && win.location.href) || '');
    const id = api.config.downloader && !addressSong() ? api.songId() : null;
    return id ? `https://music.youtube.com/watch?v=${encodeURIComponent(id)}` : href;
  };
  api.songId();

  // The first page errors of each load go to the Tests log, so a broken page explains itself.
  let errorsSent = 0;
  const reportError = (text) => {
    if (errorsSent >= 20) return;
    errorsSent += 1;
    api.log(`Page error: ${String(text).slice(0, 200)}`);
  };
  // A failed image or script load has no message: name the element and host instead (blocked
  // ad requests show up here too).
  const describeError = (event) => {
    if (!event) return 'unknown';
    if (event.message) return event.message;
    const target = event.target;
    const src = target && (target.currentSrc || target.src || target.href);
    if (target && target.tagName) {
      let host = '';
      try { host = src ? new URL(String(src)).host : ''; } catch (_) { host = ''; }
      return `${String(target.tagName).toLowerCase()} failed to load${host ? ` from ${host}` : ''}`;
    }
    return event.type || 'unknown';
  };
  api.describeError = describeError;
  if (typeof win.addEventListener === 'function') {
    win.addEventListener('error', (event) => reportError(describeError(event)), true);
    win.addEventListener('unhandledrejection', (event) => {
      const reason = event && event.reason;
      reportError(`unhandled rejection: ${reason && reason.message ? reason.message : reason}`);
    }, true);
  }
})();
