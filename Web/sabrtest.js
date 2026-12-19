// Runs only in the downloader's hidden page: a speed test beside the play-through download. When
// the page's player opens its SABR stream (wholefile.js passes the request on), this reads the
// request's client and proof-of-origin token, takes the song's audio formats from the page's
// player response (adprune.js keeps them), and asks the same address for the whole song with
// googlevideo's SabrStream (sabrlib.js), which tells YouTube it has played up to what it already
// has, so the next part comes at once. It reports how long that took and how much came; nothing
// is saved, and the play-through copy carries on. One try per song per page. YouTube holds back
// all but the first minute until it has verified the page; the test then stops and says so. The
// stream does not need the page to stay on the song: only a stopped download ends it, and a page
// that went elsewhere meanwhile is named in the result.
const MusicAppSabrTest = (() => {
  'use strict';
  // The test gives up after this long.
  const LIMIT_MS = 120000;
  // Nothing new for this long: YouTube is holding the rest back.
  const QUIET_MS = 8000;
  // Below this share of the format's length, the song did not all come.
  const WHOLE = 0.98;
  const CHUNK = 0x8000;

  function toBase64(bytes, btoaFn) {
    let text = '';
    for (let start = 0; start < bytes.length; start += CHUNK) {
      text += String.fromCharCode.apply(null, bytes.subarray(start, start + CHUNK));
    }
    return btoaFn(text);
  }

  // The request body as bytes, from what fetch or XHR was given; null when it is something else.
  function bytesOf(body, win) {
    if (!body) return null;
    if (body instanceof win.Uint8Array) return body;
    if (body instanceof win.ArrayBuffer) return new win.Uint8Array(body);
    if (win.ArrayBuffer.isView(body)) return new win.Uint8Array(body.buffer, body.byteOffset, body.byteLength);
    return null;
  }

  // The audio format to fetch: Opus first, then the highest bitrate; no voice-boost or
  // range-compressed copies when a plain one exists.
  function pick(formats) {
    const plain = formats.filter((format) => !format.isDrc && !format.isVb);
    const pool = plain.length ? plain : formats;
    const opus = (format) => (String(format.mimeType || '').includes('opus') ? 1 : 0);
    return pool.slice().sort((a, b) => opus(b) - opus(a) || (b.bitrate || 0) - (a.bitrate || 0))[0];
  }

  // What the stream needs, from the page's SABR request and its player response, or why not.
  function inputs(lib, { href, body, player, win }) {
    const bytes = bytesOf(body, win);
    if (!bytes) return { ok: false, reason: 'the SABR request had no body to read' };
    let request;
    try {
      request = lib.VideoPlaybackAbrRequest.decode(bytes);
    } catch (_) {
      return { ok: false, reason: 'the SABR request could not be read' };
    }
    const context = request.streamerContext || {};
    if (!context.clientInfo) return { ok: false, reason: 'the SABR request names no client' };
    const streaming = (player && player.streamingData) || {};
    const formats = (streaming.adaptiveFormats || [])
      .filter((format) => String(format.mimeType || '').startsWith('audio/'))
      .map((format) => lib.buildSabrFormat(format));
    if (!formats.length) return { ok: false, reason: 'no audio formats in the page\'s player response' };
    const shared = player.playerConfig && player.playerConfig.mediaCommonConfig &&
      player.playerConfig.mediaCommonConfig.mediaUstreamerRequestConfig;
    const ustreamer = (shared && shared.videoPlaybackUstreamerConfig) ||
      (request.videoPlaybackUstreamerConfig && request.videoPlaybackUstreamerConfig.length
        ? toBase64(request.videoPlaybackUstreamerConfig, win.btoa) : '');
    if (!ustreamer) return { ok: false, reason: 'no stream configuration' };
    return {
      ok: true,
      // The page's own address: the one in the player response is refused (403) until the page's
      // player has worked out its `n` parameter.
      url: href,
      formats,
      audio: pick(formats),
      clientInfo: context.clientInfo,
      poToken: context.poToken && context.poToken.length ? toBase64(context.poToken, win.btoa) : undefined,
      ustreamer,
    };
  }

  // The line for the Tests log.
  function summary({ bytes, length, seconds, requests, error, moved }) {
    const kb = (value) => `${Math.round(value / 1024)} KB`;
    const share = length > 0 ? bytes / length : 0;
    const whole = length > 0 && share >= WHOLE && !error;
    const amount = length > 0 ? `${kb(bytes)} of ${kb(length)} (${Math.round(share * 100)}%)` : kb(bytes);
    const verdict = whole ? 'whole song' : 'not the whole song';
    const why = error ? `; stopped: ${error}` : '';
    const left = moved ? `; the page went to ${moved.to || 'no song'} after ${moved.seconds.toFixed(1)} s` : '';
    return `${verdict}, ${amount} in ${seconds.toFixed(1)} s with ${requests} requests${why}${left}`;
  }

  // Fetches the song through the stream, counting bytes; resolves with the summary's numbers.
  async function run(lib, found, { videoId, fetchFn, now, setTimer, clearTimer, stopped, pageSong }) {
    const started = now();
    let requests = 0;
    const stream = new lib.SabrStream({
      fetchFunction: (url, init) => { requests += 1; return fetchFn(url, init); },
      videoId,
      formats: found.formats,
      clientInfo: found.clientInfo,
      poToken: found.poToken,
      serverAbrStreamingUrl: found.url,
      videoPlaybackUstreamerConfig: found.ustreamer,
    });
    let error = '';
    stream.on('error', (failure) => { error = (failure && failure.message) || String(failure); });
    let protection = 0;
    stream.on('streamProtectionStatusUpdate', (update) => { protection = (update && update.status) || 0; });
    const stop = (reason) => { error = error || reason; stream.abort(); };
    const timer = setTimer(() => stop('over 2 minutes'), LIMIT_MS);
    const wait = () => setTimer(() => stop(protection > 1
      ? `YouTube holds the rest back until it has verified the page (status ${protection})`
      : 'nothing more came'), QUIET_MS);
    let quiet = wait();
    let bytes = 0;
    let moved = null;
    try {
      const { audioStream } = stream.start({
        enabledTrackTypes: lib.EnabledTrackTypes.AUDIO_ONLY, audioFormat: found.audio, maxRetries: 3,
      });
      const reader = audioStream.getReader();
      for (;;) {
        const { done, value } = await reader.read();
        if (done) break;
        bytes += value.length;
        clearTimer(quiet);
        quiet = wait();
        const song = pageSong();
        if (!moved && song !== videoId) moved = { to: song, seconds: (now() - started) / 1000 };
        if (stopped()) {
          error = error || 'the download was stopped';
          await stream.abort();
          break;
        }
      }
    } catch (failure) {
      error = error || (failure && failure.message) || String(failure);
    }
    clearTimer(timer);
    clearTimer(quiet);
    const length = Number(found.audio.contentLength) || 0;
    return { bytes, length, seconds: (now() - started) / 1000, requests, error, moved };
  }

  function install(win, api, lib) {
    const nativeFetch = typeof win.fetch === 'function' ? win.fetch : null;
    const tried = new Set();
    const report = (text) => api.post({ type: 'offline', kind: 'sabrTest', text });
    const currentId = () => {
      const match = /[?&]v=([^&#]+)/.exec(String(win.location.href || ''));
      return match ? decodeURIComponent(match[1]) : null;
    };

    // wholefile.js: the page opened its SABR stream for `videoId` with this request; `body` may
    // be a promise (a Request's body is read that way).
    api.sabrSeen = (videoId, href, body, credentials) => {
      if (!nativeFetch || !lib || tried.has(videoId)) return;
      tried.add(videoId);
      Promise.resolve(body).catch(() => null).then((bytes) => start(videoId, href, bytes, credentials))
        .catch((failure) => report(`failed (${failure && failure.message})`));
    };

    const start = (videoId, href, body, credentials) => {
      const player = api.playerResponses && api.playerResponses.get(videoId);
      const found = inputs(lib, { href, body, player, win });
      if (!found.ok) {
        report(`not run (${found.reason})`);
        return;
      }
      report(`started (itag ${found.audio.itag}, ${found.poToken ? 'with' : 'no'} token)`);
      run(lib, found, {
        videoId,
        // Sent like the page's own request: its credentials, no headers of the library's (a
        // protobuf content type would need a CORS preflight the page never makes).
        fetchFn: (url, init) => nativeFetch.call(win, String(url), {
          method: init.method, body: init.body, signal: init.signal, credentials,
        }),
        now: () => Date.now(),
        setTimer: (fn, ms) => win.setTimeout(fn, ms),
        clearTimer: (id) => win.clearTimeout(id),
        stopped: () => Boolean(api.stopDownload),
        pageSong: currentId,
      }).then((result) => report(summary(result)), (failure) => report(`failed (${failure && failure.message})`));
    };
  }

  return { LIMIT_MS, QUIET_MS, WHOLE, pick, inputs, summary, run, install };
})();

if (typeof window !== 'undefined' && window.__musicApp && window.__musicAppConfig && window.__musicAppConfig.downloader) {
  MusicAppSabrTest.install(window, window.__musicApp, window.MusicAppSabrLib);
}
