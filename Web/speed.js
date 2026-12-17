// Plays the main page's songs at the speed picked in the app's player (1 is normal), keeping
// the pitch or, for "sped up" and "slowed" sound, letting it follow the speed. The player sets
// its own speed back for each new song, so the speed is applied again when a song loads, starts
// or changes speed; ads are left at their own speed. A player that keeps refusing is left alone
// for that song. Not in the downloader's page: there download.js sets the speed, and setting it
// back to normal would make the downloader step down to 2× (it counts each reset as a refusal).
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
    let keepPitch = true;
    const tries = new WeakMap();

    // WebKit has had both names; setting one it lacks is harmless.
    const setPitch = (media) => {
      if (media.preservesPitch !== keepPitch) media.preservesPitch = keepPitch;
      if ('webkitPreservesPitch' in media && media.webkitPreservesPitch !== keepPitch) media.webkitPreservesPitch = keepPitch;
    };

    const adShowing = () => {
      const player = doc.querySelector('#movie_player, .html5-video-player');
      return Boolean(player && player.classList && (player.classList.contains('ad-showing')
        || player.classList.contains('ad-interrupting')));
    };

    const apply = (media) => {
      if (!media || typeof media.playbackRate !== 'number' || adShowing()) return;
      setPitch(media);
      if (media.playbackRate === speed) return;
      const count = (tries.get(media) || 0) + 1;
      tries.set(media, count);
      if (count > MAX_TRIES) return;
      if (count === MAX_TRIES) api.log(`The player kept its own speed (${media.playbackRate}×)`);
      media.playbackRate = speed;
    };

    api.setSpeed = (value, pitch) => {
      speed = clean(value);
      keepPitch = pitch !== false;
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

if (typeof window !== 'undefined' && window.__musicApp && !(window.__musicAppConfig && window.__musicAppConfig.downloader)) {
  MusicAppSpeed.install(window, window.__musicApp);
}
