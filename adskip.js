// Last resort for an ad that still starts: mute it at once, press skip when the button exists,
// otherwise run it to its end, then unmute. Reports each ad and how it ended.
const MusicAppAdSkip = (() => {
  'use strict';
  const SKIP_SELECTORS = [
    '.ytp-ad-skip-button-modern',
    '.ytp-ad-skip-button',
    '.ytp-skip-ad-button',
    '.ytp-ad-skip-button-container button',
  ];

  // Where to seek an ad element so it ends now, or null when it cannot be seeked yet.
  function seekTarget(duration, currentTime) {
    if (!Number.isFinite(duration) || duration <= 0) return null;
    const target = Math.max(0, duration - 0.1);
    return currentTime < target - 0.15 ? target : null;
  }

  function install(win, api) {
    const doc = win.document;
    let ad = null;

    const isShowing = () => {
      const player = doc.querySelector('#movie_player, .html5-video-player');
      return Boolean(player && (player.classList.contains('ad-showing') ||
        player.classList.contains('ad-interrupting')));
    };

    const check = () => {
      const showing = isShowing();
      const media = doc.querySelector('#movie_player video, .html5-video-player video, video');
      if (showing && !ad) {
        ad = { started: Date.now(), how: 'ran out', mutedByUs: false };
        api.event('adDetected');
      }
      if (showing && media) {
        if (!media.muted) {
          api.adMuting = true;
          media.muted = true;
          ad.mutedByUs = true;
        }
        const skip = SKIP_SELECTORS.map((selector) => doc.querySelector(selector)).find(Boolean);
        if (skip) {
          skip.click();
          ad.how = 'skip button';
        } else {
          const target = seekTarget(media.duration, media.currentTime);
          if (target !== null) {
            try {
              media.currentTime = target;
              ad.how = 'seeked to end';
            } catch (_) {
              // Not seekable yet; the next check tries again.
            }
          }
        }
      }
      if (!showing && ad) {
        if (ad.mutedByUs && media) media.muted = false;
        api.adMuting = false;
        api.event('adEnded', { how: ad.how, seconds: Math.round((Date.now() - ad.started) / 100) / 10 });
        ad = null;
      }
    };

    win.setInterval(check, 250);
  }

  return { SKIP_SELECTORS, seekTarget, install };
})();

if (typeof window !== 'undefined' && window.__musicApp) {
  MusicAppAdSkip.install(window, window.__musicApp);
}
