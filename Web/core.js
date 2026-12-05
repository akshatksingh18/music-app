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
    },
  };

  Object.defineProperty(win, '__musicApp', { value: api, enumerable: false, configurable: false });

  // The first page errors of each load go to the Tests log, so a broken page explains itself.
  let errorsSent = 0;
  const reportError = (text) => {
    if (errorsSent >= 20) return;
    errorsSent += 1;
    api.log(`Page error: ${String(text).slice(0, 200)}`);
  };
  if (typeof win.addEventListener === 'function') {
    win.addEventListener('error', (event) => reportError(event && (event.message || event.type)), true);
    win.addEventListener('unhandledrejection', (event) => {
      const reason = event && event.reason;
      reportError(`unhandled rejection: ${reason && reason.message ? reason.message : reason}`);
    }, true);
  }
})();
