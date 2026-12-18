// Runs only in the downloader's hidden page: plays the song muted and as fast as the player
// lets it (offline.js copies the audio as it arrives), keeps it going, and tells Swift the speed
// reached and when the song ended. The player may set its own speed back; after a few tries the
// downloader settles for a slower one, for that song only.
const MusicAppDownload = (() => {
  'use strict';
  const RATES = [16, 8, 4, 2, 1];
  const MAX_RESETS = 3;

  // The next speed down after the player kept refusing `rate`.
  function lower(rate) {
    const index = RATES.indexOf(rate);
    return index < 0 || index === RATES.length - 1 ? 1 : RATES[index + 1];
  }

  function install(win, api) {
    const doc = win.document;
    let target = RATES[0];
    let resets = 0;
    let reported = null;

    const adShowing = () => {
      const player = doc.querySelector('#movie_player, .html5-video-player');
      return Boolean(player && (player.classList.contains('ad-showing') || player.classList.contains('ad-interrupting')));
    };

    const apply = (media) => {
      if (!media || adShowing()) return;
      if (!media.muted) media.muted = true;
      if (media.playbackRate !== target) {
        try {
          media.playbackRate = target;
        } catch (_) {
          target = lower(target);
        }
      }
    };

    const report = (media) => {
      if (!media || adShowing() || media.paused) return;
      const rate = media.playbackRate;
      if (rate === reported) return;
      reported = rate;
      api.event('downloadRate', rate);
    };

    doc.addEventListener('loadedmetadata', (event) => {
      // Each song tries the top speed again: one that refused it slows no other.
      target = RATES[0];
      resets = 0;
      reported = null;
      apply(event.target);
    }, true);
    doc.addEventListener('playing', (event) => {
      // After the end, the page's own autoplay of its next song is stopped: Swift picks the next.
      if (api.stopDownload) {
        event.target.pause();
        return;
      }
      apply(event.target);
      report(event.target);
    }, true);
    doc.addEventListener('ratechange', (event) => {
      const media = event.target;
      if (adShowing() || media.playbackRate === target) {
        report(media);
        return;
      }
      resets += 1;
      if (resets > MAX_RESETS) {
        target = lower(target);
        resets = 0;
      }
      apply(media);
    }, true);
    doc.addEventListener('volumechange', (event) => {
      if (!event.target.muted) event.target.muted = true;
    }, true);
    // A pause the downloader did not ask for (a stall, the page's own) is undone.
    doc.addEventListener('pause', (event) => {
      const media = event.target;
      if (media.ended || api.stopDownload) return;
      win.setTimeout(() => {
        if (media.paused && !media.ended && !api.stopDownload) media.play().catch(() => {});
      }, 500);
    }, true);
    doc.addEventListener('ended', () => {
      api.stopDownload = true;
      api.event('downloadEnded');
    }, true);
  }

  return { RATES, lower, install };
})();

if (typeof window !== 'undefined' && window.__musicApp && window.__musicAppConfig && window.__musicAppConfig.downloader) {
  MusicAppDownload.install(window, window.__musicApp);
}
