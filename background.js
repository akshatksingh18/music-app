// Keeps music playing with the phone locked or another app open. The page always sees itself as
// visible and focused, never receives visibility events, and a pause or mute it did not ask for
// while the app is in the background is undone. Swift sets the real state with setBackground().
const MusicAppBackground = (() => {
  'use strict';

  // Should a pause seen while in the background be undone?
  function shouldResume(media, api) {
    return api.background && !api.hasUserIntent() && !media.ended && media.paused;
  }

  // Should a mute seen while in the background be undone?
  function shouldUnmute(media, api) {
    return api.background && !api.hasUserIntent() && !api.adMuting && media.muted;
  }

  // Was this pause Akshat's own? A pause during a track change (no data loaded yet) is not.
  function isUserPause(media, api) {
    return api.hasUserIntent() && !media.ended && media.readyState >= 2;
  }

  // A pause made just before the page heard the app was leaving (WebKit pauses on the way out,
  // before Swift's message arrives) is undone when it does hear.
  const RECENT_MS = 3000;
  function shouldResumeRecent(media, api, pausedAt, now) {
    return Boolean(media) && api.background && !api.hasUserIntent() && !media.ended && media.paused
      && typeof pausedAt === 'number' && now - pausedAt <= RECENT_MS;
  }

  function install(win, api) {
    const doc = win.document;
    const docProto = win.Document.prototype;
    const fixed = (name, value) => {
      Object.defineProperty(docProto, name, {
        configurable: true,
        enumerable: true,
        get: api.disguise(function () { return value; }, Object.getOwnPropertyDescriptor(docProto, name)?.get || function () {}),
      });
    };
    fixed('visibilityState', 'visible');
    fixed('hidden', false);
    if ('webkitVisibilityState' in docProto) fixed('webkitVisibilityState', 'visible');
    if ('webkitHidden' in docProto) fixed('webkitHidden', false);

    const hasFocus = docProto.hasFocus;
    docProto.hasFocus = api.disguise(function hasFocus() { return true; }, hasFocus);

    // Capture listeners on window run before any listener the page adds on document.
    for (const type of ['visibilitychange', 'webkitvisibilitychange', 'freeze']) {
      win.addEventListener(type, (event) => event.stopImmediatePropagation(), true);
    }
    win.addEventListener('blur', (event) => {
      if (api.background) event.stopImmediatePropagation();
    }, true);
    win.addEventListener('pagehide', (event) => {
      if (api.background && event.persisted) event.stopImmediatePropagation();
    }, true);

    for (const type of ['touchend', 'click', 'keydown']) {
      doc.addEventListener(type, () => api.markUserIntent(), true);
    }

    let lastPause = null;
    api.resumeRecentPause = () => {
      if (!lastPause || !shouldResumeRecent(lastPause.media, api, lastPause.at, Date.now())) return;
      const { media } = lastPause;
      lastPause = null;
      media.play().then(
        () => api.event('backgroundResume', 'paused as the app left'),
        (error) => api.event('resumeFailed', String(error && error.name || error)),
      );
    };

    const watched = new WeakSet();
    const watch = (media) => {
      if (!media || watched.has(media)) return;
      watched.add(media);
      media.addEventListener('pause', () => {
        if (isUserPause(media, api)) {
          api.event('userPause');
          lastPause = null;
        } else if (!media.ended) {
          lastPause = { media, at: Date.now() };
        }
        if (!shouldResume(media, api)) return;
        // Give a track change a moment; resume only if it is still paused.
        win.setTimeout(() => {
          if (!shouldResume(media, api)) return;
          media.play().then(
            () => api.event('backgroundResume'),
            (error) => api.event('resumeFailed', String(error && error.name || error)),
          );
        }, 400);
      });
      media.addEventListener('volumechange', () => {
        if (!shouldUnmute(media, api)) return;
        media.muted = false;
        api.event('unmuteFix');
      });
    };
    api.watchMedia = watch;

    // A named function expression sees its own name, so the wrapper must not be called `play`.
    const MediaProto = win.HTMLMediaElement.prototype;
    const originalPlay = MediaProto.play;
    MediaProto.play = api.disguise(function playWatched() {
      try {
        watch(this);
      } catch (_) {
        // Watching is extra; the page's play must always go through.
      }
      return originalPlay.apply(this, arguments);
    }, originalPlay);

    const scan = () => doc.querySelectorAll('video, audio').forEach(watch);
    new win.MutationObserver(scan).observe(doc, { childList: true, subtree: true });
  }

  return { shouldResume, shouldUnmute, isUserPause, shouldResumeRecent, RECENT_MS, install };
})();

if (typeof window !== 'undefined' && window.__musicApp) {
  MusicAppBackground.install(window, window.__musicApp);
}
