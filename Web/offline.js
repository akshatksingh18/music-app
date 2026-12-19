// Offline test (Settings → Tests and log → Save played songs): copies the audio the page already
// received for the song playing, as it hands it to its media buffer, and sends it to Swift,
// which joins it into a file on the phone. No request of its own. Installed only while the test
// switch is on; it reports how the page plays (media buffer, HLS or a plain file) either way.
const MusicAppOffline = (() => {
  'use strict';
  const CHUNK = 0x8000;

  // The container a buffer starts with: an MP4 box name or the WebM header and cluster IDs.
  function boxType(bytes) {
    if (!bytes || bytes.length < 8) return 'short';
    if (bytes[0] === 0x1a && bytes[1] === 0x45 && bytes[2] === 0xdf && bytes[3] === 0xa3) return 'ebml';
    if (bytes[0] === 0x1f && bytes[1] === 0x43 && bytes[2] === 0xb6 && bytes[3] === 0x75) return 'cluster';
    const name = String.fromCharCode(bytes[4], bytes[5], bytes[6], bytes[7]);
    return /^[a-z]{4}$/.test(name) ? name : 'other';
  }

  // How the media element gets its audio: blob (a media buffer the page fills), HLS or a file.
  function sourceKind(src) {
    const text = String(src || '');
    if (!text) return 'none';
    if (text.startsWith('blob:')) return 'buffer';
    if (/\.m3u8|manifest\/hls/i.test(text)) return 'hls';
    return 'file';
  }

  function videoIdOf(href) {
    const match = /[?&]v=([^&#]+)/.exec(String(href || ''));
    return match ? decodeURIComponent(match[1]) : null;
  }

  // Base64 in slices, so a large buffer never builds one huge argument list.
  function toBase64(bytes, btoaFn) {
    let text = '';
    for (let start = 0; start < bytes.length; start += CHUNK) {
      text += String.fromCharCode.apply(null, bytes.subarray(start, start + CHUNK));
    }
    return btoaFn(text);
  }

  // The object in `start`'s prototype chain that defines `name` itself, or null.
  function ownerOf(start, name) {
    for (let proto = start; proto; proto = Object.getPrototypeOf(proto)) {
      if (Object.prototype.hasOwnProperty.call(proto, name)) return proto;
    }
    return null;
  }

  function bytesOf(data) {
    if (!data) return null;
    if (data instanceof ArrayBuffer) return new Uint8Array(data);
    if (ArrayBuffer.isView(data)) return new Uint8Array(data.buffer, data.byteOffset, data.byteLength);
    return null;
  }

  function install(win, api) {
    const doc = win.document;
    const buffers = new WeakMap();
    // Take numbers differ from page to page, so pieces of a reloaded page never join a take the
    // page before it left unfinished. Below wholefile.js's numbers (`TAKE_BASE`).
    let nextBuffer = 1 + Math.floor(Math.random() * 9000) * 100;
    let probedVideo = null;

    const adShowing = () => {
      const player = doc.querySelector('#movie_player, .html5-video-player');
      return Boolean(player && (player.classList.contains('ad-showing') || player.classList.contains('ad-interrupting')));
    };

    // iPhone exposes only ManagedMediaSource and ManagedSourceBuffer; their methods live on a
    // parent prototype the page cannot name (MediaSource, SourceBuffer), so wrap the owner, once.
    const wrapped = new WeakSet();
    const wrapAddSourceBuffer = (start) => {
      const proto = ownerOf(start, 'addSourceBuffer');
      if (!proto || wrapped.has(proto)) return;
      wrapped.add(proto);
      const originalAdd = proto.addSourceBuffer;
      proto.addSourceBuffer = api.disguise(function addSourceBufferWatched(mime) {
        const buffer = originalAdd.call(this, mime);
        try {
          buffers.set(buffer, { id: nextBuffer++, mime: String(mime || ''), videoId: null, index: 0 });
          api.post({ type: 'offline', kind: 'buffer', mime: String(mime || ''), videoId: videoIdOf(win.location.href) });
        } catch (_) { /* never break the page */ }
        return buffer;
      }, originalAdd);
    };
    wrapAddSourceBuffer(win.MediaSource && win.MediaSource.prototype);
    wrapAddSourceBuffer(win.ManagedMediaSource && win.ManagedMediaSource.prototype);

    const capture = (buffer, data) => {
      const info = buffers.get(buffer);
      if (!info || !info.mime.startsWith('audio/') || adShowing()) return;
      const bytes = bytesOf(data);
      if (!bytes || !bytes.length) return;
      // A buffer belongs to the song that was playing when its first piece arrived.
      if (!info.videoId) info.videoId = videoIdOf(win.location.href);
      if (!info.videoId) return;
      api.post({
        type: 'offline', kind: 'chunk', take: info.id, videoId: info.videoId, mime: info.mime,
        index: info.index++, box: boxType(bytes), data: toBase64(bytes, win.btoa),
      });
    };

    for (const BufferClass of [win.SourceBuffer, win.ManagedSourceBuffer]) {
      const proto = ownerOf(BufferClass && BufferClass.prototype, 'appendBuffer');
      if (!proto || wrapped.has(proto)) continue;
      wrapped.add(proto);
      const originalAppend = proto.appendBuffer;
      proto.appendBuffer = api.disguise(function appendBufferWatched(data) {
        try { capture(this, data); } catch (_) { /* never break the page */ }
        return originalAppend.call(this, data);
      }, originalAppend);
    }

    const element = () => doc.querySelector('video, audio');
    const report = (kind) => {
      const media = element();
      api.post({ type: 'offline', kind, videoId: videoIdOf(win.location.href), position: media ? media.currentTime || 0 : 0 });
    };
    doc.addEventListener('loadedmetadata', () => {
      const media = element();
      const videoId = videoIdOf(win.location.href);
      if (!media || videoId === probedVideo) return;
      probedVideo = videoId;
      api.post({
        type: 'offline', kind: 'probe', videoId, source: sourceKind(media.currentSrc || media.src),
        mediaSource: Boolean(win.MediaSource), managed: Boolean(win.ManagedMediaSource),
      });
    }, true);
    doc.addEventListener('seeking', () => report('seeked'), true);
    doc.addEventListener('ended', () => report('ended'), true);
  }

  return { boxType, sourceKind, videoIdOf, toBase64, bytesOf, ownerOf, install };
})();

if (typeof window !== 'undefined' && window.__musicApp) {
  MusicAppOffline.install(window, window.__musicApp);
}
