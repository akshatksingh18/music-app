// Plays the main page's songs at the speed picked in the app's player (1 is normal). The
// player sets its own speed back for each new song, so the speed is applied again when a song
// loads, starts or changes speed; ads are left at their own speed. A player that keeps refusing
// is left alone for that song.
const MusicAppSpeed = (() => {
  'use strict';
  const SPEEDS = [0.75, 1, 1.25, 1.5, 2];
  const MAX_TRIES = 8;

  // A speed the app offers, else normal.
  function clean(value) {
    const speed = Number(value);
    return SPEEDS.includes(speed) ? speed : 1;
  }

  function install(win, api) {
    const doc = win.document;
    let speed = 1;
    const tries = new WeakMap();

    const adShowing = () => {
      const player = doc.querySelector('#movie_player, .html5-video-player');
      return Boolean(player && player.classList && (player.classList.contains('ad-showing')
        || player.classList.contains('ad-interrupting')));
    };

    const apply = (media) => {
      if (!media || typeof media.playbackRate !== 'number' || adShowing()) return;
      if (media.playbackRate === speed) return;
      const count = (tries.get(media) || 0) + 1;
      tries.set(media, count);
      if (count > MAX_TRIES) return;
      if (count === MAX_TRIES) api.log(`The player kept its own speed (${media.playbackRate}×)`);
      media.playbackRate = speed;
    };

    api.setSpeed = (value) => {
      speed = clean(value);
      doc.querySelectorAll('video, audio').forEach((media) => {
        tries.delete(media);
        apply(media);
      });
    };

    doc.addEventListener('loadedmetadata', (event) => {
      tries.delete(event.target);
      apply(event.target);
    }, true);
    doc.addEventListener('playing', (event) => apply(event.target), true);
    doc.addEventListener('ratechange', (event) => apply(event.target), true);
  }

  return { SPEEDS, MAX_TRIES, clean, install };
})();

if (typeof window !== 'undefined' && window.__musicApp) {
  MusicAppSpeed.install(window, window.__musicApp);
}
