// Runs only in the downloader's hidden page. When the page's player asks YouTube's video servers
// for the song's audio, this fetches that same address (signed by the page itself) for the whole
// file in a few large ranges and sends it to Swift as one take, so a song downloads in seconds
// instead of playing through. The page keeps playing meanwhile and offline.js keeps copying it:
// when the address cannot be used (SABR streaming, no length, a refused range, not a media file,
// another song) that copy is the fallback; a SABR request also goes to the SABR test
// (sabrtest.js, `api.sabrSeen`) with its body, copied from the page's Request. One try per song
// per page; Swift's switch (`api.wholeFile`, else the config's) turns it off.
const MusicAppWholeFile = (() => {
  'use strict';
  // Bytes asked for per request, and sent to Swift per message.
  const PART = 2 * 1024 * 1024;
  const MESSAGE = 256 * 1024;
  // Take numbers apart from offline.js's buffers (`OfflineTake.wholeFileBase` in MusicCore).
  const TAKE_BASE = 1000000;
  // Parameters of a streaming request that a whole-file request leaves out.
  const STREAM_PARAMS = new Set(['range', 'rn', 'rbuf', 'ump', 'srfvp']);
  const CHUNK = 0x8000;

  function isMediaRequest(href) {
    return /^https:\/\/[^/?#]+\.googlevideo\.com\/videoplayback\?/.test(String(href || ''));
  }

  // What a media request of the page allows: the whole-file address, its type and length, or
  // why not. `audio` says whether it was the song's audio at all (the page also asks for video).
  function plan(href) {
    const text = String(href || '');
    if (!isMediaRequest(text)) return { audio: false, ok: false, reason: 'not a media request' };
    const at = text.indexOf('?');
    const pairs = text.slice(at + 1).split('&').filter(Boolean);
    const values = {};
    for (const pair of pairs) {
      const eq = pair.indexOf('=');
      let value = eq < 0 ? '' : pair.slice(eq + 1);
      try { value = decodeURIComponent(value.replace(/\+/g, ' ')); } catch (_) { /* kept as sent */ }
      values[eq < 0 ? pair : pair.slice(0, eq)] = value;
    }
    // A SABR request names no format (audio and video come in one stream), so it is said first:
    // otherwise it would pass as video and the log would never say why no whole file came.
    if (values.sabr === '1') return { audio: true, ok: false, sabr: true, reason: 'the page streams with SABR' };
    const mime = values.mime || '';
    if (!mime.startsWith('audio/')) return { audio: false, ok: false, reason: 'not audio' };
    const length = Number(values.clen);
    if (!Number.isInteger(length) || length <= 0) return { audio: true, ok: false, reason: 'the address gives no file length' };
    // The signed parameters stay exactly as the page wrote them; only the streaming ones go.
    const kept = pairs.filter((pair) => !STREAM_PARAMS.has(pair.split('=')[0]));
    return { audio: true, ok: true, mime, length, duration: Number(values.dur) || 0, base: `${text.slice(0, at + 1)}${kept.join('&')}` };
  }

  // The byte ranges to ask for, first to last byte of each (inclusive), `size` at a time.
  function parts(length, size = PART) {
    const ranges = [];
    for (let start = 0; start < length; start += size) ranges.push([start, Math.min(start + size, length) - 1]);
    return ranges;
  }

  function partURL(base, start, end) {
    return `${base}&range=${start}-${end}`;
  }

  // A file's first bytes: the WebM or MP4 header, else null (an error page, not audio).
  function header(bytes) {
    if (!bytes || bytes.length < 8) return null;
    if (bytes[0] === 0x1a && bytes[1] === 0x45 && bytes[2] === 0xdf && bytes[3] === 0xa3) return 'ebml';
    return String.fromCharCode(bytes[4], bytes[5], bytes[6], bytes[7]) === 'ftyp' ? 'ftyp' : null;
  }

  function videoIdOf(href) {
    const match = /[?&]v=([^&#]+)/.exec(String(href || ''));
    return match ? decodeURIComponent(match[1]) : null;
  }

  // Base64 in slices, so a large part never builds one huge argument list.
  function toBase64(bytes, btoaFn) {
    let text = '';
    for (let start = 0; start < bytes.length; start += CHUNK) {
      text += String.fromCharCode.apply(null, bytes.subarray(start, start + CHUNK));
    }
    return btoaFn(text);
  }

  function install(win, api) {
    const doc = win.document;
    const nativeFetch = typeof win.fetch === 'function' ? win.fetch : null;
    const tried = new Set();
    let nextTake = TAKE_BASE;

    const enabled = () => (typeof api.wholeFile === 'boolean' ? api.wholeFile : api.config.wholeFile !== false);
    const currentId = () => videoIdOf(win.location.href);
    const report = (message) => api.post(Object.assign({ type: 'offline' }, message));
    const adShowing = () => {
      const player = doc.querySelector('#movie_player, .html5-video-player');
      return Boolean(player && (player.classList.contains('ad-showing') || player.classList.contains('ad-interrupting')));
    };

    async function fetchWhole(videoId, found, credentials) {
      const take = nextTake;
      nextTake += 1;
      const fail = (reason) => report({ kind: 'wholeFileFailed', videoId, take, reason });
      report({ kind: 'wholeFileStart', videoId, take, bytes: found.length });
      let index = 0;
      let received = 0;
      try {
        for (const [start, end] of parts(found.length)) {
          if (api.stopDownload || currentId() !== videoId) return fail('the page moved on');
          const response = await nativeFetch.call(win, partURL(found.base, start, end), { credentials, cache: 'no-store' });
          if (!response.ok) return fail(`YouTube answered ${response.status}`);
          const bytes = new Uint8Array(await response.arrayBuffer());
          if (bytes.length !== end - start + 1) return fail(`a part came back short (${bytes.length} of ${end - start + 1} bytes)`);
          const box = start === 0 ? header(bytes) : 'part';
          if (!box) return fail('the answer is not a media file');
          if (currentId() !== videoId) return fail('the page moved on');
          for (let at = 0; at < bytes.length; at += MESSAGE) {
            report({
              kind: 'chunk', take, videoId, mime: found.mime, index, box: index === 0 ? box : 'part',
              data: toBase64(bytes.subarray(at, Math.min(at + MESSAGE, bytes.length)), win.btoa),
            });
            index += 1;
          }
          received += bytes.length;
          report({ kind: 'wholeFileProgress', videoId, take, fraction: received / found.length });
        }
        // The file must be the song the page plays, not an ad's or a song the page left.
        const media = doc.querySelector('video, audio');
        const playing = media && Number.isFinite(media.duration) ? media.duration : 0;
        if (currentId() !== videoId) return fail('the page moved on');
        if (found.duration > 0 && playing > 0 && Math.abs(playing - found.duration) > 2) {
          return fail(`not this song (${Math.round(found.duration)} s; the page plays ${Math.round(playing)} s)`);
        }
        return report({ kind: 'wholeFileDone', videoId, take, bytes: received });
      } catch (error) {
        return fail(`the request failed (${error && error.message ? error.message : String(error)})`);
      }
    }

    // A request's body: what fetch was given beside the address, or a copy of the Request's own
    // (a promise; made before the page's fetch uses the Request up).
    const bodyOf = (input, init) => {
      if (init && init.body) return init.body;
      return input && typeof input === 'object' && typeof input.clone === 'function' ? input.clone().arrayBuffer() : null;
    };

    // A media request of the page: the first audio one of each song starts the whole-file fetch.
    // `readBody` is called only for the request the SABR test uses.
    const consider = (href, credentials, readBody) => {
      if (!nativeFetch || !enabled() || api.stopDownload || adShowing()) return;
      const videoId = currentId();
      if (!videoId || tried.has(videoId)) return;
      const found = plan(href);
      if (!found.audio) return;
      tried.add(videoId);
      if (!found.ok) {
        report({ kind: 'wholeFileFailed', videoId, take: 0, reason: found.reason });
        if (found.sabr && typeof api.sabrSeen === 'function') api.sabrSeen(videoId, href, readBody(), credentials);
        return;
      }
      fetchWhole(videoId, found, credentials);
    };

    if (nativeFetch) {
      win.fetch = api.disguise(function fetchWatched(input, init) {
        try {
          const href = typeof input === 'string' ? input : (input && (input.url || input.href)) || '';
          if (isMediaRequest(href)) {
            const asked = (init && init.credentials) || (input && typeof input === 'object' && input.credentials);
            consider(href, asked || 'same-origin', () => bodyOf(input, init));
          }
        } catch (_) { /* never break the page */ }
        return nativeFetch.apply(this, arguments);
      }, nativeFetch);
    }

    const XHR = win.XMLHttpRequest;
    if (XHR && XHR.prototype && typeof XHR.prototype.open === 'function') {
      const addresses = new WeakMap();
      const originalOpen = XHR.prototype.open;
      XHR.prototype.open = api.disguise(function openWatched(method, url) {
        try { addresses.set(this, String(url)); } catch (_) { /* never break the page */ }
        return originalOpen.apply(this, arguments);
      }, originalOpen);
      const originalSend = XHR.prototype.send;
      XHR.prototype.send = api.disguise(function sendWatched() {
        try {
          const href = addresses.get(this);
          const body = arguments[0];
          if (isMediaRequest(href)) consider(href, this.withCredentials ? 'include' : 'same-origin', () => body);
        } catch (_) { /* never break the page */ }
        return originalSend.apply(this, arguments);
      }, originalSend);
    }
  }

  return { TAKE_BASE, PART, isMediaRequest, plan, parts, partURL, header, install };
})();

if (typeof window !== 'undefined' && window.__musicApp && window.__musicAppConfig && window.__musicAppConfig.downloader) {
  MusicAppWholeFile.install(window, window.__musicApp);
}
