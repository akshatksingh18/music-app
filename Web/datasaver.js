// Asks the page's player for its lowest video quality: the app never shows the video (the page
// sits behind its screens, and the downloader's page is hidden), so "Official Video" songs
// otherwise fetch video for nothing. Audio is a separate stream and is not affected. The player
// function is YouTube's own and may be missing; the first try logs whether it was there.
const MusicAppDataSaver = (() => {
  'use strict';
  const QUALITY = 'tiny';

  // Lowers the quality of `player`; returns true when the player offers the call.
  function lowerQuality(player) {
    if (!player) return false;
    let done = false;
    if (typeof player.setPlaybackQualityRange === 'function') {
      try {
        player.setPlaybackQualityRange(QUALITY, QUALITY);
        done = true;
      } catch (_) { /* the player refused; the next song tries again */ }
    }
    if (typeof player.setPlaybackQuality === 'function') {
      try {
        player.setPlaybackQuality(QUALITY);
        done = true;
      } catch (_) { /* as above */ }
    }
    return done;
  }

  function install(win, api) {
    const doc = win.document;
    let logged = false;
    const apply = () => {
      const done = lowerQuality(doc.querySelector('#movie_player'));
      if (!logged) {
        logged = true;
        api.log(done ? 'Data saver: video set to the lowest quality' : 'Data saver: the player offers no quality setting');
      }
    };
    doc.addEventListener('loadedmetadata', apply, true);
    doc.addEventListener('playing', apply, true);
  }

  return { QUALITY, lowerQuality, install };
})();

if (typeof window !== 'undefined' && window.__musicApp) {
  MusicAppDataSaver.install(window, window.__musicApp);
}
