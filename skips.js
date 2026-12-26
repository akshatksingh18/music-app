// Skips the non-music parts of music videos (SponsorBlock's music_offtopic), which Swift looks
// up and hands over with setSkips(videoId, segments). A part is skipped when playback runs into
// it, or when the parts arrive within the first seconds of it; seeking into one plays it.
const MusicAppSkips = (() => {
  'use strict';
  // Most time between two timeupdates of ordinary play (WebKit sends about four a second).
  const NATURAL_STEP = 2;
  // How far into a part its skip still applies when the parts arrive after it began.
  const LATE_WINDOW = 10;
  // A part this close to its end is left to finish.
  const END_MARGIN = 0.5;

  // The index of the part to skip now, or -1.
  function pick(segments, time, previous, done) {
    for (let index = 0; index < segments.length; index += 1) {
      const part = segments[index];
      if (done.has(index) || time < part.start || time >= part.end - END_MARGIN) continue;
      const ranInto = previous !== null && previous < part.start + END_MARGIN && time - previous >= 0
        && time - previous <= NATURAL_STEP;
      const arrived = previous === null && time - part.start <= LATE_WINDOW;
      if (ranInto || arrived) return index;
    }
    return -1;
  }

  function videoIdOf(href) {
    const match = /[?&]v=([^&#]+)/.exec(String(href || ''));
    return match ? decodeURIComponent(match[1]) : null;
  }

  function clean(segments) {
    return (Array.isArray(segments) ? segments : [])
      .map((part) => ({ start: Number(part && part.start), end: Number(part && part.end) }))
      .filter((part) => Number.isFinite(part.start) && Number.isFinite(part.end) && part.end > part.start);
  }

  function install(win, api) {
    const doc = win.document;
    let current = null;

    api.setSkips = (videoId, segments) => {
      const parts = clean(segments);
      current = videoId && parts.length ? { videoId: String(videoId), parts, done: new Set(), previous: null } : null;
    };

    const adShowing = () => {
      const player = doc.querySelector('#movie_player, .html5-video-player');
      return Boolean(player && player.classList && (player.classList.contains('ad-showing')
        || player.classList.contains('ad-interrupting')));
    };

    doc.addEventListener('timeupdate', (event) => {
      const element = event && event.target;
      if (!current || !element || typeof element.currentTime !== 'number') return;
      if (videoIdOf(String(win.location && win.location.href || '')) !== current.videoId || adShowing()) return;
      const time = element.currentTime;
      // Back to an earlier point (a seek back, repeat one): its parts skip again.
      if (current.previous !== null && time < current.previous - 1) current.done.clear();
      const index = pick(current.parts, time, current.previous, current.done);
      current.previous = time;
      if (index < 0) return;
      const part = current.parts[index];
      current.done.add(index);
      const duration = Number.isFinite(element.duration) ? element.duration : Infinity;
      const target = Math.min(part.end, duration);
      element.currentTime = target;
      current.previous = target;
      api.log(`Skipped a non-music part (${Math.round(part.start)}–${Math.round(part.end)} s)`);
    }, true);
  }

  return { NATURAL_STEP, LATE_WINDOW, pick, videoIdOf, clean, install };
})();

if (typeof window !== 'undefined' && window.__musicApp) {
  MusicAppSkips.install(window, window.__musicApp);
}
