// Runs only in the downloader's hidden page: the fast way to fetch a song. The page streams with
// SABR, so there is no plain address to fetch; instead this reads the client and proof-of-origin
// token of the page's own first SABR request (wholefile.js passes it on), takes the song's audio
// formats from the page's player response (adprune.js keeps them), and asks the same address for
// the whole song with googlevideo's SabrStream (sabrlib.js), which tells YouTube it has played up
// to what it already has, so the next part comes at once. wholefile.js sends the bytes to Swift;
// anything short of every byte fails, and the copy of the song playing through is used. YouTube
// holds back all but the first minute from a page it has not verified (seen signed out).
const MusicAppSabr = (() => {
  'use strict';
  // Nothing new for this long: YouTube is holding the rest back.
  const QUIET_MS = 12000;
  // Bytes gathered before they go on to Swift.
  const MESSAGE = 256 * 1024;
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

  // The audio format to fetch: Opus first, then the highest bitrate; no dubbed or described
  // track, and no voice-boost or range-compressed copy, when a plain one exists.
  function pick(formats) {
    const without = (list, skip) => {
      const kept = list.filter((format) => !skip(format));
      return kept.length ? kept : list;
    };
    const original = without(formats, (f) => f.isDubbed || f.isAutoDubbed || f.isDescriptive || f.isSecondary);
    const pool = without(original, (f) => f.isDrc || f.isVb);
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
    const audio = pick(formats);
    // Without the length there is no telling whether the whole song came.
    if (!(Number(audio.contentLength) > 0)) return { ok: false, reason: 'the audio format gives no length' };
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
      audio,
      clientInfo: context.clientInfo,
      poToken: context.poToken && context.poToken.length ? toBase64(context.poToken, win.btoa) : undefined,
      ustreamer,
    };
  }

  // Fetches the song through the stream, passing its bytes to `send` in order; resolves with how
  // much came, and `error` unless it was every byte.
  async function run(lib, found, { videoId, fetchFn, now, setTimer, clearTimer, stopped, send }) {
    const started = now();
    const length = Number(found.audio.contentLength);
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
    stream.on('error', (failure) => { error = error || (failure && failure.message) || String(failure); });
    let protection = 0;
    stream.on('streamProtectionStatusUpdate', (update) => { protection = (update && update.status) || 0; });
    const abort = () => Promise.resolve(stream.abort()).catch(() => {});
    const wait = () => setTimer(() => {
      error = error || (protection > 1
        ? `YouTube holds the rest back until it has verified the page (status ${protection})` : 'nothing more came');
      abort();
    }, QUIET_MS);
    let quiet = wait();
    let bytes = 0;
    let held = [];
    let heldSize = 0;
    const flush = () => {
      if (!heldSize) return true;
      const joined = new Uint8Array(heldSize);
      let at = 0;
      for (const piece of held) { joined.set(piece, at); at += piece.length; }
      held = [];
      heldSize = 0;
      return send(joined);
    };
    try {
      const { audioStream } = stream.start({
        enabledTrackTypes: lib.EnabledTrackTypes.AUDIO_ONLY, audioFormat: found.audio, maxRetries: 3,
      });
      const reader = audioStream.getReader();
      for (;;) {
        const { done, value } = await reader.read();
        if (done) break;
        clearTimer(quiet);
        quiet = wait();
        bytes += value.length;
        held.push(value);
        heldSize += value.length;
        if (stopped()) error = error || 'the download was stopped';
        else if (heldSize >= MESSAGE && !flush()) error = error || 'the answer is not a media file';
        if (error) {
          await abort();
          break;
        }
      }
    } catch (failure) {
      error = error || (failure && failure.message) || String(failure);
    }
    clearTimer(quiet);
    const kb = (value) => Math.round(value / 1024);
    if (!error && bytes !== length) error = `${kb(bytes)} of ${kb(length)} KB came`;
    else if (error && bytes) error = `${error}, after ${kb(bytes)} of ${kb(length)} KB`;
    if (!error && !flush()) error = 'the answer is not a media file';
    return { bytes, length, seconds: (now() - started) / 1000, requests, error };
  }

  function install(win, api, lib) {
    const nativeFetch = typeof win.fetch === 'function' ? win.fetch : null;
    if (!nativeFetch || !lib) return;
    // The page opened its SABR stream for `videoId` with this request; `body` may be a promise (a
    // Request's body is read that way). `begin` hears the type and length before the first
    // `send`. Resolves with `run`'s numbers, and in seconds the file's length and the song's own.
    api.sabrFetch = async ({ videoId, href, body, credentials, stopped, begin, send }) => {
      const bytes = await Promise.resolve(body).catch(() => null);
      const player = api.playerResponses && api.playerResponses.get(videoId);
      const found = inputs(lib, { href, body: bytes, player, win });
      if (!found.ok) return { error: found.reason };
      begin(String(found.audio.mimeType || ''), Number(found.audio.contentLength));
      const result = await run(lib, found, {
        videoId,
        stopped,
        send,
        // Sent like the page's own request: its credentials, no headers of the library's (a
        // protobuf content type would need a CORS preflight the page never makes).
        fetchFn: (url, init) => nativeFetch.call(win, String(url), {
          method: init.method, body: init.body, signal: init.signal, credentials,
        }),
        now: () => Date.now(),
        setTimer: (fn, ms) => win.setTimeout(fn, ms),
        clearTimer: (id) => win.clearTimeout(id),
      });
      return Object.assign(result, {
        duration: (Number(found.audio.approxDurationMs) || 0) / 1000,
        songLength: Number(player.videoDetails && player.videoDetails.lengthSeconds) || 0,
      });
    };
  }

  return { QUIET_MS, MESSAGE, pick, inputs, run, install };
})();

if (typeof window !== 'undefined' && window.__musicApp && window.__musicAppConfig && window.__musicAppConfig.downloader) {
  MusicAppSabr.install(window, window.__musicApp, window.MusicAppSabrLib);
}
