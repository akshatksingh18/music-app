// Before the shared page scripts: gives them on Android what they find on the iPhone, the
// `webkit` message channel and the Media Session API that Android's WebView leaves out.
(() => {
  'use strict';
  if (window.webkit && window.webkit.messageHandlers) return;
  const native = window.encoreNative;
  window.webkit = { messageHandlers: { musicApp: { postMessage: (message) => native.postMessage(JSON.stringify(message)) } } };
  if (navigator.mediaSession) return;
  class MediaMetadata {
    constructor(init) {
      const from = init || {};
      this.title = from.title || '';
      this.artist = from.artist || '';
      this.album = from.album || '';
      this.artwork = from.artwork || [];
    }
  }
  class MediaSession {
    constructor() {
      this.metadata = null;
      this.playbackState = 'none';
    }
    setActionHandler() {}
    setPositionState() {}
  }
  window.MediaMetadata = MediaMetadata;
  window.MediaSession = MediaSession;
  Object.defineProperty(navigator, 'mediaSession', { value: new MediaSession(), configurable: true });
})();

// Why the song asked for has not started, for the app to say so (`Player.watchStart`).
window.__encoreWhy = () => {
  const player = document.querySelector('#movie_player');
  const media = document.querySelector('video');
  const answer = (player && player.getPlayerResponse && player.getPlayerResponse()) || {};
  const status = answer.playabilityStatus || {};
  return {
    status: status.status || '',
    reason: status.reason || '',
    state: player && player.getPlayerState ? player.getPlayerState() : null,
    failed: player && player.getVideoStats ? String((player.getVideoStats() || {}).debug_error || '') : '',
    streams: ((answer.streamingData || {}).adaptiveFormats || []).length,
    media: media ? { ready: media.readyState, network: media.networkState, paused: media.paused, at: media.currentTime, error: media.error ? `${media.error.code} ${media.error.message}` : '' } : null,
    path: location.pathname,
  };
};
