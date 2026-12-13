// The player's Video view: while it is on, only the song's <video> shows, filling the web view
// (which the app moves into the player's artwork square), at a watchable quality. Off, the page
// is as it was and the data saver's lowest quality comes back. Swift calls setVideoMode().
// Picture in Picture (experimental): togglePictureInPicture() floats the video over other apps
// with WebKit's presentation mode; the quality stays up while it floats.
const MusicAppVideo = (() => {
  'use strict';
  const CLASS = 'musicapp-video';
  const CHAIN = 'musicapp-video-chain';
  const TARGET = 'musicapp-video-target';
  const STYLE_ID = 'musicapp-video-style';
  // About 480p: sharp in the artwork square, far less data than HD.
  const QUALITY = 'large';
  const PIP = 'picture-in-picture';

  // Everything hidden but the video and the elements around it; those lose anything that would
  // trap a fixed element (transforms, filters, containment) or hide it (display: none).
  const STYLE = [
    `html.${CLASS}, html.${CLASS} body { background: #000 !important; overflow: hidden !important; }`,
    `html.${CLASS} body * { visibility: hidden !important; }`,
    `html.${CLASS} .${CHAIN} { visibility: visible !important; display: block !important; opacity: 1 !important;`
      + ' transform: none !important; filter: none !important; perspective: none !important;'
      + ' contain: none !important; will-change: auto !important; }',
    `html.${CLASS} video.${TARGET} { visibility: visible !important; display: block !important; opacity: 1 !important;`
      + ' position: fixed !important; top: 0 !important; left: 0 !important; right: auto !important; bottom: auto !important;'
      + ' width: 100vw !important; height: 100vh !important; max-width: none !important; max-height: none !important;'
      + ' object-fit: contain !important; z-index: 2147483647 !important; background: #000 !important;'
      + ' transform: none !important; }',
  ].join('\n');

  // Marks (or unmarks) the video and every element above it.
  function mark(video, on) {
    for (let node = video; node && node.classList; node = node.parentElement) {
      if (on) node.classList.add(node === video ? TARGET : CHAIN);
      else node.classList.remove(node === video ? TARGET : CHAIN);
    }
  }

  function findVideo(doc) {
    return doc.querySelector('#movie_player video') || doc.querySelector('video');
  }

  // Asks YouTube's player for `quality`; true when it offers the call.
  function setQuality(player, quality) {
    if (!player) return false;
    let done = false;
    for (const [name, args] of [['setPlaybackQualityRange', [quality, quality]], ['setPlaybackQuality', [quality]]]) {
      if (typeof player[name] !== 'function') continue;
      try {
        player[name](...args);
        done = true;
      } catch (_) { /* refused; the next song tries again */ }
    }
    return done;
  }

  function install(win, api) {
    const doc = win.document;
    let marked = null;

    const ensureStyle = () => {
      if (doc.getElementById(STYLE_ID)) return;
      const style = doc.createElement('style');
      style.id = STYLE_ID;
      style.textContent = STYLE;
      (doc.head || doc.documentElement).appendChild(style);
    };

    const apply = () => {
      const video = api.videoMode ? findVideo(doc) : null;
      if (marked && marked !== video) {
        mark(marked, false);
        marked = null;
      }
      if (video) {
        ensureStyle();
        mark(video, true);
        marked = video;
        setQuality(doc.querySelector('#movie_player'), QUALITY);
      }
      if (api.videoMode) doc.documentElement.classList.add(CLASS);
      else doc.documentElement.classList.remove(CLASS);
    };

    api.setVideoMode = (on) => {
      const was = Boolean(api.videoMode);
      api.videoMode = Boolean(on);
      apply();
      if (was && !api.videoMode && !api.pictureInPicture && typeof api.lowerQuality === 'function') api.lowerQuality();
      api.log(api.videoMode ? (marked ? 'Video shown' : 'Video on; waiting for the video') : 'Video hidden');
    };

    // Returns what it did: 'picture-in-picture', 'inline', 'unsupported' or 'refused'.
    api.togglePictureInPicture = () => {
      const video = findVideo(doc);
      const offered = video && typeof video.webkitSetPresentationMode === 'function'
        && (typeof video.webkitSupportsPresentationMode !== 'function'
          || video.webkitSupportsPresentationMode('picture-in-picture'));
      if (!offered) {
        api.log('Picture in Picture: not offered');
        return 'unsupported';
      }
      const next = video.webkitPresentationMode === PIP ? 'inline' : PIP;
      try {
        video.webkitSetPresentationMode(next);
      } catch (_) {
        api.log('Picture in Picture: refused');
        return 'refused';
      }
      return next;
    };

    doc.addEventListener('webkitpresentationmodechanged', (event) => {
      const on = Boolean(event && event.target && event.target.webkitPresentationMode === PIP);
      if (on === Boolean(api.pictureInPicture)) return;
      api.pictureInPicture = on;
      if (on) setQuality(doc.querySelector('#movie_player'), QUALITY);
      else if (!api.videoMode && typeof api.lowerQuality === 'function') api.lowerQuality();
      if (typeof api.event === 'function') api.event('pictureInPicture', on);
      api.log(on ? 'Picture in Picture on' : 'Picture in Picture off');
    }, true);

    // A new song can bring a new video element: keep the one playing marked.
    for (const type of ['loadedmetadata', 'playing']) {
      doc.addEventListener(type, () => { if (api.videoMode) apply(); }, true);
    }
  }

  return { CLASS, CHAIN, TARGET, QUALITY, STYLE, mark, findVideo, setQuality, install };
})();

if (typeof window !== 'undefined' && window.__musicApp) {
  MusicAppVideo.install(window, window.__musicApp);
}
