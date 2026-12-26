// Tests for the page scripts' pure logic and the JSON.parse wrapper, in a plain Node context.
// Run: node --test tests/web.test.mjs
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import vm from 'node:vm';

const read = (name) => readFileSync(new URL(`../Web/${name}`, import.meta.url), 'utf8');

// Runs a script in a fresh context and returns the value of `expression` evaluated after it.
function load(files, expression, extra = {}) {
  const context = vm.createContext({ ...extra });
  context.window = context;
  let result;
  for (const [index, file] of files.entries()) {
    const tail = index === files.length - 1 ? `\n;${expression}` : '';
    result = vm.runInContext(read(file) + tail, context, { filename: file });
  }
  return { context, result };
}

const playerResponse = () => ({
  responseContext: {},
  playabilityStatus: { status: 'OK' },
  streamingData: { adaptiveFormats: [] },
  videoDetails: { videoId: 'synthetic01' },
  adPlacements: [{ kind: 'preroll' }],
  playerAds: [{ kind: 'overlay' }],
  adSlots: [{ kind: 'slot' }],
});

test('pruneAds removes the three ad keys from a player response', () => {
  const { result: prune } = load(['adprune.js'], 'MusicAppPrune');
  const response = playerResponse();
  assert.equal(prune.pruneAds(response), 3);
  for (const key of prune.AD_KEYS) assert.equal(key in response, false);
  assert.deepEqual(response.videoDetails, { videoId: 'synthetic01' });
});

test('pruneAds reaches a nested playerResponse and arrays of responses', () => {
  const { result: prune } = load(['adprune.js'], 'MusicAppPrune');
  const wrapped = { playerResponse: playerResponse(), response: {} };
  assert.equal(prune.pruneAds(wrapped), 3);
  assert.equal('adPlacements' in wrapped.playerResponse, false);
  const batch = [playerResponse(), { other: true }];
  assert.equal(prune.pruneAds(batch), 3);
});

test('pruneAds leaves objects that are not player responses alone', () => {
  const { result: prune } = load(['adprune.js'], 'MusicAppPrune');
  const other = { adPlacements: ['kept'], contents: {} };
  assert.equal(prune.pruneAds(other), 0);
  assert.deepEqual(other.adPlacements, ['kept']);
  assert.equal(prune.pruneAds(null), 0);
  assert.equal(prune.pruneAds('text'), 0);
});

test('installed JSON.parse strips ads, reports them and still looks native', () => {
  const events = [];
  const channel = { postMessage: (message) => events.push(message) };
  const { result } = load(
    ['core.js', 'adprune.js'],
    `[JSON.parse(${JSON.stringify(JSON.stringify(playerResponse()))}), JSON.parse.toString()]`,
    { webkit: { messageHandlers: { musicApp: channel } } },
  );
  const [parsed, source] = result;
  assert.equal('adPlacements' in parsed, false);
  assert.equal(parsed.videoDetails.videoId, 'synthetic01');
  assert.match(source, /\[native code\]/);
  assert.deepEqual(events.map((event) => [event.type, event.name, event.detail.count]), [['event', 'adDataRemoved', 3]]);
});

test('installed JSON.parse returns ordinary values unchanged', () => {
  const { result } = load(['core.js', 'adprune.js'], 'JSON.parse(\'{"a":[1,2],"adSlots":1}\')');
  assert.deepEqual(JSON.parse(JSON.stringify(result)), { a: [1, 2], adSlots: 1 });
});

test('ytInitialPlayerResponse is pruned when the page assigns it', () => {
  const { result } = load(
    ['core.js', 'adprune.js'],
    `window.ytInitialPlayerResponse = ${JSON.stringify(playerResponse())}; 'adPlacements' in window.ytInitialPlayerResponse`,
  );
  assert.equal(result, false);
});

test('background rules resume and unmute only when the page did it in the background', () => {
  const { result: background } = load(['background.js'], 'MusicAppBackground');
  const api = { background: true, adMuting: false, hasUserIntent: () => false };
  assert.equal(background.shouldResume({ paused: true, ended: false }, api), true);
  assert.equal(background.shouldResume({ paused: true, ended: true }, api), false);
  assert.equal(background.shouldResume({ paused: true, ended: false }, { ...api, background: false }), false);
  assert.equal(background.shouldResume({ paused: true, ended: false }, { ...api, hasUserIntent: () => true }), false);
  assert.equal(background.shouldUnmute({ muted: true }, api), true);
  assert.equal(background.shouldUnmute({ muted: true }, { ...api, adMuting: true }), false);
});

test('a pause just before the page heard the app leave is undone only when recent and not his', () => {
  const { result: background } = load(['background.js'], 'MusicAppBackground');
  const api = { background: true, hasUserIntent: () => false };
  const media = { paused: true, ended: false };
  assert.equal(background.shouldResumeRecent(media, api, 1000, 1000 + background.RECENT_MS), true);
  assert.equal(background.shouldResumeRecent(media, api, 1000, 1001 + background.RECENT_MS), false, 'too old');
  assert.equal(background.shouldResumeRecent(media, { ...api, background: false }, 1000, 1500), false);
  assert.equal(background.shouldResumeRecent(media, { ...api, hasUserIntent: () => true }, 1000, 1500), false);
  assert.equal(background.shouldResumeRecent({ paused: false, ended: false }, api, 1000, 1500), false);
  assert.equal(background.shouldResumeRecent({ paused: true, ended: true }, api, 1000, 1500), false);
  assert.equal(background.shouldResumeRecent(media, api, undefined, 1500), false);
  assert.equal(background.shouldResumeRecent(null, api, 1000, 1500), false);
});

test('setBackground(true) plays a media WebKit paused a moment before, but not his own pause', () => {
  const result = loadPage(['core.js', 'background.js'], `
    const media = new HTMLMediaElement();
    media.play();
    Object.assign(media, { paused: true, ended: false, readyState: 4 });
    media.listeners.pause();
    window.__musicApp.setBackground(true);
    const afterSystemPause = media.plays;
    window.__musicApp.setBackground(false);
    window.__musicApp.markUserIntent();
    media.listeners.pause();
    window.__musicApp.userIntentUntil = 0;
    window.__musicApp.setBackground(true);
    [afterSystemPause, media.plays]
  `);
  assert.deepEqual(Array.from(result), [2, 2]);
});

test('a pause is the user\'s only with intent, data loaded and the song not over', () => {
  const { result: background } = load(['background.js'], 'MusicAppBackground');
  const intent = { hasUserIntent: () => true };
  assert.equal(background.isUserPause({ ended: false, readyState: 4 }, intent), true);
  assert.equal(background.isUserPause({ ended: false, readyState: 0 }, intent), false, 'track change');
  assert.equal(background.isUserPause({ ended: true, readyState: 4 }, intent), false);
  assert.equal(background.isUserPause({ ended: false, readyState: 4 }, { hasUserIntent: () => false }), false);
});

test('claim drops a second press of the same group within the window only', () => {
  const { result: bridge } = load(['bridge.js'], 'MusicAppBridge');
  const lastRun = {};
  assert.equal(bridge.claim(lastRun, 'pause', 1000), true);
  assert.equal(bridge.claim(lastRun, 'play', 1500), false, 'play and pause share a group');
  assert.equal(bridge.claim(lastRun, 'nexttrack', 1500), true);
  assert.equal(bridge.claim(lastRun, 'next', 1600), false, 'WebKit and app names share a group');
  assert.equal(bridge.claim(lastRun, 'play', 1000 + bridge.DEDUPE_MS), true);
});

// A minimal page: enough DOM for background.js and bridge.js to install, with originals that
// count their calls, so a wrapper that calls itself (or never calls through) fails here.
const FAKE_PAGE = `
  class Target { addEventListener(type, fn) { (this.listeners ||= {})[type] = fn; } }
  class Document extends Target {}
  Object.defineProperty(Document.prototype, 'visibilityState', { configurable: true, get() { return 'hidden'; } });
  Object.defineProperty(Document.prototype, 'hidden', { configurable: true, get() { return true; } });
  Document.prototype.hasFocus = function hasFocus() { return false; };
  Document.prototype.querySelectorAll = function () { return []; };
  Document.prototype.querySelector = function () { return null; };
  class HTMLMediaElement extends Target {}
  HTMLMediaElement.prototype.play = function play() { this.plays = (this.plays || 0) + 1; return Promise.resolve(); };
  class MediaSession {}
  MediaSession.prototype.setActionHandler = function setActionHandler(action, handler) {
    (this.registered ||= {})[action] = handler;
  };
  class MutationObserver { observe() {} }
  window.Document = Document;
  window.HTMLMediaElement = HTMLMediaElement;
  window.MediaSession = MediaSession;
  window.MutationObserver = MutationObserver;
  window.document = new Document();
  window.navigator = { mediaSession: new MediaSession() };
  window.location = { href: 'https://music.youtube.com/watch?v=synthetic01' };
  window.addEventListener = function () {};
  window.setInterval = function () { return 0; };
  window.setTimeout = function () { return 0; };
  window.__events = [];
  window.webkit = { messageHandlers: { musicApp: { postMessage: (m) => window.__events.push(m) } } };
`;

function loadPage(files, expression) {
  const context = vm.createContext({});
  context.window = context;
  vm.runInContext(FAKE_PAGE, context, { filename: 'fake-page.js' });
  for (const file of files) vm.runInContext(read(file), context, { filename: file });
  return vm.runInContext(expression, context);
}

test('the play wrapper calls the real play once and keeps its source text', () => {
  const result = loadPage(['core.js', 'background.js'], `
    const media = new HTMLMediaElement();
    media.play();
    media.play();
    [media.plays, HTMLMediaElement.prototype.play.toString().includes('this.plays')]
  `);
  assert.deepEqual(Array.from(result), [2, true]);
});

test('the page always looks visible and focused', () => {
  const result = loadPage(['core.js', 'background.js'],
    '[document.visibilityState, document.hidden, document.hasFocus()]');
  assert.deepEqual(Array.from(result), ['visible', false, true]);
});

test('setActionHandler registers a wrapper that runs the page handler once per press', () => {
  const result = loadPage(['core.js', 'background.js', 'bridge.js'], `
    let calls = 0;
    navigator.mediaSession.setActionHandler('nexttrack', () => { calls += 1; });
    const registered = navigator.mediaSession.registered.nexttrack;
    registered({ action: 'nexttrack' });
    registered({ action: 'nexttrack' });
    window.__musicApp.command('next');
    [calls, window.__events.filter((e) => e.name === 'remoteAction').length]
  `);
  assert.deepEqual(Array.from(result), [1, 1]);
});

test('a null action handler passes straight through', () => {
  const result = loadPage(['core.js', 'background.js', 'bridge.js'], `
    navigator.mediaSession.setActionHandler('pause', null);
    navigator.mediaSession.registered.pause
  `);
  assert.equal(result, null);
});

test('bestArtwork picks the largest image', () => {
  const { result: bridge } = load(['bridge.js'], 'MusicAppBridge');
  const art = [
    { src: 'https://example.invalid/small.jpg', sizes: '60x60' },
    { src: 'https://example.invalid/large.jpg', sizes: '544x544' },
    { src: 'https://example.invalid/mid.jpg', sizes: '226x226' },
  ];
  assert.equal(bridge.bestArtwork(art), 'https://example.invalid/large.jpg');
  assert.equal(bridge.bestArtwork([]), null);
  assert.equal(bridge.bestArtwork(undefined), null);
});

test('stateKey ignores position but not play state', () => {
  const { result: bridge } = load(['bridge.js'], 'MusicAppBridge');
  const base = { title: 'T', artist: 'A', album: '', artwork: null, duration: 200.2, playing: true, adShowing: false };
  assert.equal(bridge.stateKey({ ...base, position: 1 }), bridge.stateKey({ ...base, position: 90 }));
  assert.notEqual(bridge.stateKey(base), bridge.stateKey({ ...base, playing: false }));
});

test('seekTarget ends an ad unless it is already at its end', () => {
  const { result: skip } = load(['adskip.js'], 'MusicAppAdSkip');
  assert.equal(skip.seekTarget(15, 2), 14.9);
  assert.equal(skip.seekTarget(15, 14.88), null);
  assert.equal(skip.seekTarget(NaN, 0), null);
  assert.equal(skip.seekTarget(0, 0), null);
});

test('blocklist is valid content-blocker JSON with block actions', () => {
  const rules = JSON.parse(read('blocklist.json'));
  assert.ok(Array.isArray(rules) && rules.length > 0);
  for (const rule of rules) {
    assert.equal(typeof rule.trigger['url-filter'], 'string');
    assert.equal(rule.action.type, 'block');
    assert.doesNotMatch(rule.trigger['url-filter'], /\|/, 'WebKit rules have no alternation');
  }
});

// ---------- api.js ----------

test('cookieValue finds one cookie among many', () => {
  const { result: apiScript } = load(['api.js'], 'MusicAppApi');
  assert.equal(apiScript.cookieValue('a=1; SAPISID=xyz/AB; b=2', 'SAPISID'), 'xyz/AB');
  assert.equal(apiScript.cookieValue('a=1', 'SAPISID'), null);
});

test('authorization signs with SAPISID the way YouTube web apps do', async () => {
  const { createHash, webcrypto } = await import('node:crypto');
  const { result: apiScript } = load(['api.js'], 'MusicAppApi', { TextEncoder });
  const header = await apiScript.authorization('x=1; SAPISID=abc', 'https://music.youtube.com', 1_700_000_000_500, webcrypto.subtle);
  const hash = createHash('sha1').update('1700000000 abc https://music.youtube.com').digest('hex');
  assert.equal(header, `SAPISIDHASH 1700000000_${hash}`);
  assert.equal(await apiScript.authorization('x=1', 'https://music.youtube.com', 0, webcrypto.subtle), null);
});

test('play targets become page endpoints and fallback addresses', () => {
  const { result: apiScript } = load(['api.js'], 'MusicAppApi');
  assert.deepEqual(JSON.parse(JSON.stringify(apiScript.endpointFor({ videoId: 'v1', playlistId: 'RDAMVMv1' }))),
    { watchEndpoint: { videoId: 'v1', playlistId: 'RDAMVMv1' } });
  assert.deepEqual(JSON.parse(JSON.stringify(apiScript.endpointFor({ playlistId: 'PL1' }))), { watchPlaylistEndpoint: { playlistId: 'PL1' } });
  assert.equal(apiScript.watchPath({ videoId: 'v1', playlistId: 'PL 1' }), '/watch?v=v1&list=PL%201');
});

const API_PAGE = `
  class CustomEvent { constructor(type, init) { this.type = type; this.detail = init && init.detail; } }
  window.CustomEvent = CustomEvent;
  window.__navigations = [];
  const app = { dispatchEvent(event) { window.__navigations.push(event.detail.endpoint); } };
  const baseQuery = Document.prototype.querySelector;
  Document.prototype.querySelector = function (selector) { return selector === 'ytmusic-app' ? app : baseQuery.call(this, selector); };
  window.location.origin = 'https://music.youtube.com';
`;

function loadApiPage(expression) {
  const context = vm.createContext({});
  context.window = context;
  vm.runInContext(FAKE_PAGE, context, { filename: 'fake-page.js' });
  vm.runInContext(API_PAGE, context, { filename: 'api-page.js' });
  for (const file of ['core.js', 'background.js', 'api.js', 'bridge.js']) vm.runInContext(read(file), context, { filename: file });
  return vm.runInContext(expression, context);
}

test('a next press plays the queued song once, then the page goes on as before', () => {
  const result = loadApiPage(`
    let pageNext = 0;
    navigator.mediaSession.setActionHandler('nexttrack', () => { pageNext += 1; });
    window.__musicApp.setUpNext({ videoId: 'queued1', playlistId: 'RDAMVMqueued1' });
    window.__musicApp.command('next');
    const afterFirst = [pageNext, window.__navigations.length];
    const started = window.__events.filter((e) => e.name === 'upNextStarted').map((e) => e.detail);
    [afterFirst, started, window.__navigations[0].watchEndpoint.videoId, window.__musicApp.upNext]
  `);
  assert.deepEqual(JSON.parse(JSON.stringify(result)), [[0, 1], ['queued1'], 'queued1', null]);
});

test('the queued song takes over in the last moment of a song, not before', () => {
  const result = loadApiPage(`
    window.__musicApp.setUpNext({ videoId: 'queued2' });
    const onTime = document.listeners.timeupdate;
    onTime({ target: { duration: 200, currentTime: 150 } });
    const early = window.__navigations.length;
    onTime({ target: { duration: 200, currentTime: 199.5 } });
    [early, window.__navigations.length, window.__musicApp.upNext]
  `);
  assert.deepEqual(JSON.parse(JSON.stringify(result)), [0, 1, null]);
});

test('repeat one keeps the queued song waiting until the song is left', () => {
  const result = loadApiPage(`
    window.__musicApp.setUpNext({ videoId: 'queued3' });
    window.__musicApp.setRepeat('one');
    const media = { duration: 200, currentTime: 199.5, plays: 0, play() { this.plays += 1; return Promise.resolve(); } };
    document.listeners.timeupdate({ target: media });
    const repeating = window.__navigations.length;
    window.__musicApp.command('next');
    [repeating, media.currentTime, media.plays, window.__navigations.length]
  `);
  assert.deepEqual(JSON.parse(JSON.stringify(result)), [0, 0, 1, 1]);
});

test('the song playing, queued again, starts over in place', () => {
  const result = loadApiPage(`
    const media = { currentTime: 199.5, plays: 0, play() { this.plays += 1; return Promise.resolve(); } };
    const query = Document.prototype.querySelector;
    Document.prototype.querySelector = function (selector) { return selector === 'video' ? media : query.call(this, selector); };
    window.__musicApp.songId = () => 'same';
    window.__musicApp.setUpNext({ videoId: 'same' });
    window.__musicApp.takeUpNext();
    [media.currentTime, media.plays, window.__navigations.length]
  `);
  assert.deepEqual(JSON.parse(JSON.stringify(result)), [0, 1, 0]);
});

test('request refuses endpoints other than the reads and account sync\'s writes', async () => {
  for (const endpoint of ['account/account_menu', 'like/dislike', 'playlist/get_add_to_playlist']) {
    await assert.rejects(loadApiPage(`window.__musicApp.request('${endpoint}', {})`), /Unknown endpoint/);
  }
  for (const endpoint of ['music/get_search_suggestions', 'like/like', 'like/removelike', 'playlist/create', 'browse/edit_playlist', 'playlist/delete']) {
    const sent = await loadApiPage(`window.__musicApp.request('${endpoint}', {}).then(() => 'sent', (error) => String(error))`);
    assert.doesNotMatch(String(sent), /Unknown endpoint/, endpoint);
  }
});

test('repeat one starts a song again with nothing queued; off and all leave its end alone', () => {
  const result = loadApiPage(`
    ['off', 'all', 'one', 'nonsense'].map((mode) => {
      window.__musicApp.setRepeat(mode);
      const media = { duration: 200, currentTime: 199.5, play() { return Promise.resolve(); } };
      document.listeners.timeupdate({ target: media });
      return [window.__musicApp.repeatMode(), media.currentTime];
    })
  `);
  assert.deepEqual(JSON.parse(JSON.stringify(result)), [['off', 199.5], ['all', 199.5], ['one', 0], ['off', 199.5]]);
});

test('the repeat command steps through off, all and one', () => {
  const result = loadApiPage(`
    let now = 1e6;
    Date.now = () => (now += 5000);
    [1, 2, 3].map(() => { window.__musicApp.command('repeat', 0); return window.__musicApp.repeatMode(); })
  `);
  assert.deepEqual(JSON.parse(JSON.stringify(result)), ['all', 'one', 'off']);
});

test('offline helpers read containers, sources, song IDs and base64', () => {
  const { result: offline } = load(['offline.js'], 'MusicAppOffline', { ArrayBuffer, Uint8Array });
  const box = (name) => Uint8Array.from([0, 0, 0, 24, ...Buffer.from(name)]);
  assert.equal(offline.boxType(box('ftyp')), 'ftyp');
  assert.equal(offline.boxType(box('moof')), 'moof');
  assert.equal(offline.boxType(Uint8Array.from([0x1a, 0x45, 0xdf, 0xa3, 1, 2, 3, 4])), 'ebml');
  assert.equal(offline.boxType(Uint8Array.from([1, 2])), 'short');
  assert.equal(offline.sourceKind('blob:https://music.youtube.com/abc'), 'buffer');
  assert.equal(offline.sourceKind('https://example.test/manifest/hls_playlist/x.m3u8'), 'hls');
  assert.equal(offline.sourceKind(''), 'none');
  const bytes = new Uint8Array(70000).map((_, i) => i % 251);
  const encoded = offline.toBase64(bytes, (s) => Buffer.from(s, 'binary').toString('base64'));
  assert.deepEqual(Buffer.from(encoded, 'base64'), Buffer.from(bytes));
});

test('the offline wrappers pass every buffer through and copy only audio', () => {
  const context = vm.createContext({ ArrayBuffer, Uint8Array });
  context.window = context;
  vm.runInContext(FAKE_PAGE, context, { filename: 'fake-page.js' });
  // Each page numbers its takes from its own random start.
  vm.runInContext('Math.random = () => 0.5;', context);
  vm.runInContext(`
    class SourceBuffer {}
    SourceBuffer.prototype.appendBuffer = function appendBuffer(data) { (this.appended ||= []).push(data.byteLength); };
    class MediaSource {}
    MediaSource.prototype.addSourceBuffer = function addSourceBuffer(mime) { this.added = (this.added || 0) + 1; return new SourceBuffer(); };
    class ManagedMediaSource extends MediaSource {}
    window.SourceBuffer = SourceBuffer;
    window.MediaSource = MediaSource;
    window.ManagedMediaSource = ManagedMediaSource;
    window.btoa = (text) => 'b64:' + text.length;
  `, context);
  for (const file of ['core.js', 'offline.js']) vm.runInContext(read(file), context, { filename: file });
  const result = vm.runInContext(`
    const source = new ManagedMediaSource();
    const audio = source.addSourceBuffer('audio/mp4; codecs="mp4a.40.2"');
    const video = source.addSourceBuffer('video/mp4; codecs="avc1"');
    audio.appendBuffer(new Uint8Array([0, 0, 0, 24, 102, 116, 121, 112, 1, 2]));
    audio.appendBuffer(new Uint8Array([0, 0, 0, 24, 109, 111, 111, 102]).buffer);
    video.appendBuffer(new Uint8Array(16));
    const chunks = window.__events.filter((e) => e.type === 'offline' && e.kind === 'chunk');
    [source.added, audio.appended.length, video.appended.length, chunks.length,
     chunks.map((c) => c.box).join(','), chunks[0].videoId, chunks[0].take, chunks[1].index,
     SourceBuffer.prototype.appendBuffer.toString().includes('appended')]
  `, context);
  assert.deepEqual(Array.from(result), [2, 2, 1, 2, 'ftyp,moof', 'synthetic01', 450001, 1, true]);
});

test('the offline wrappers find methods iPhone hides on unnamed parent classes', () => {
  const context = vm.createContext({ ArrayBuffer, Uint8Array });
  context.window = context;
  vm.runInContext(FAKE_PAGE, context, { filename: 'fake-page.js' });
  // Like iPhone: only the Managed classes are on window; the methods live on their parents.
  vm.runInContext(`
    class HiddenBuffer {}
    HiddenBuffer.prototype.appendBuffer = function appendBuffer(data) { (this.appended ||= []).push(data.byteLength); };
    class ManagedSourceBuffer extends HiddenBuffer {}
    class HiddenSource {}
    HiddenSource.prototype.addSourceBuffer = function addSourceBuffer(mime) { this.added = (this.added || 0) + 1; return new ManagedSourceBuffer(); };
    class ManagedMediaSource extends HiddenSource {}
    window.ManagedSourceBuffer = ManagedSourceBuffer;
    window.ManagedMediaSource = ManagedMediaSource;
    window.btoa = (text) => 'b64:' + text.length;
  `, context);
  for (const file of ['core.js', 'offline.js']) vm.runInContext(read(file), context, { filename: file });
  const result = vm.runInContext(`
    const source = new ManagedMediaSource();
    const audio = source.addSourceBuffer('audio/mp4; codecs="mp4a.40.2"');
    audio.appendBuffer(new Uint8Array([0, 0, 0, 24, 102, 116, 121, 112, 1, 2]));
    const events = window.__events.filter((e) => e.type === 'offline');
    [source.added, audio.appended.length,
     events.filter((e) => e.kind === 'buffer').length, events.filter((e) => e.kind === 'chunk').length]
  `, context);
  assert.deepEqual(Array.from(result), [1, 1, 1, 1]);
});

test('page errors name a failed load by element and host, never its path', () => {
  const { result: describe } = load(['core.js'], '__musicApp.describeError', { URL });
  assert.equal(describe({ message: 'boom' }), 'boom');
  assert.equal(describe({ type: 'error', target: { tagName: 'IMG', src: 'https://ads.example.test/pagead/x?id=1' } }),
    'img failed to load from ads.example.test');
  assert.equal(describe({ type: 'error', target: { tagName: 'SCRIPT', src: '' } }), 'script failed to load');
  assert.equal(describe({ type: 'error' }), 'error');
});

test('the downloader page mutes, speeds up, steps down when refused and reports the end', () => {
  const { result: download } = load(['download.js'], 'MusicAppDownload');
  assert.equal(download.lower(16), 8);
  assert.equal(download.lower(2), 1);
  assert.equal(download.lower(1), 1);

  const context = vm.createContext({});
  context.window = context;
  vm.runInContext(FAKE_PAGE + "\nwindow.__musicAppConfig = { downloader: true };", context, { filename: 'fake-page.js' });
  for (const file of ['core.js', 'download.js']) vm.runInContext(read(file), context, { filename: file });
  const result = vm.runInContext(`
    const on = document.listeners;
    const media = { muted: false, playbackRate: 1, paused: false, ended: false };
    on.loadedmetadata({ target: media });
    const first = [media.muted, media.playbackRate];
    on.playing({ target: media });
    // The player sets its own speed back four times: the downloader settles for 8.
    for (let i = 0; i < 4; i += 1) { media.playbackRate = 1; on.ratechange({ target: media }); }
    const settled = media.playbackRate;
    const next = { muted: false, playbackRate: 1, paused: false, ended: false };
    on.loadedmetadata({ target: next });
    const nextSong = next.playbackRate;
    media.muted = false;
    on.volumechange({ target: media });
    on.ended({ target: media });
    const events = window.__events.filter((e) => e.type === 'event').map((e) => e.name + ':' + e.detail);
    [first, settled, nextSong, media.muted, window.__musicApp.stopDownload, events]
  `, context);
  assert.deepEqual(JSON.parse(JSON.stringify(result)), [[true, 16], 8, 16, true, 'ended', ['downloadRate:16', 'downloadEnded:null']]);
});

test('the downloader page never plays a moment of sound, which would stop the music', () => {
  const context = vm.createContext({});
  context.window = context;
  vm.runInContext(FAKE_PAGE + `
    window.__musicAppConfig = { downloader: true };
    Object.defineProperty(HTMLMediaElement.prototype, 'muted', {
      configurable: true, enumerable: true,
      get() { return Boolean(this.silent); }, set(value) { this.silent = value; },
    });
    const nativePlay = HTMLMediaElement.prototype.play;
    HTMLMediaElement.prototype.play = function () { this.silentAtPlay = this.muted; return nativePlay.call(this); };
  `, context, { filename: 'fake-page.js' });
  for (const file of ['core.js', 'background.js', 'download.js']) vm.runInContext(read(file), context, { filename: file });
  const result = vm.runInContext(`
    const media = new HTMLMediaElement();
    media.play();
    const started = [media.plays, media.silentAtPlay];
    media.muted = false;
    [...started, media.muted]
  `, context);
  assert.deepEqual(Array.from(result), [1, true, true]);
});

// The downloader page's script with the last timers kept, to run by hand.
function loadDownloadPage() {
  const context = vm.createContext({});
  context.window = context;
  vm.runInContext(FAKE_PAGE + "\nwindow.__musicAppConfig = { downloader: true }; window.__timers = []; window.setTimeout = (fn, ms) => window.__timers.push([fn, ms]);",
    context, { filename: 'fake-page.js' });
  for (const file of ['core.js', 'download.js']) vm.runInContext(read(file), context, { filename: file });
  return context;
}

test('the downloader page reports a song whole once its buffer reaches the end, and only once', () => {
  const result = vm.runInContext(`
    const on = document.listeners;
    let end = 60;
    const media = { muted: true, playbackRate: 1, currentTime: 12, duration: 203.3, buffered: { length: 1, end: () => end } };
    on.loadedmetadata({ target: media });
    on.timeupdate({ target: media });
    const early = window.__events.filter((e) => e.kind === 'ended').length;
    end = 203;
    on.progress({ target: media });
    on.timeupdate({ target: media });
    on.emptied({ target: media });
    [early, window.__events.filter((e) => e.kind === 'ended').map((e) => [e.type, e.videoId, e.position]), window.__timers.length]
  `, loadDownloadPage());
  assert.deepEqual(JSON.parse(JSON.stringify(result)), [0, [['offline', 'synthetic01', 12]], 0]);
});

// YouTube Music closes its player view in a small window: the address then names no song.
test('the downloader page keeps track of its song when the address stops naming it', () => {
  const result = vm.runInContext(`
    const on = document.listeners;
    let playerId = 'synthetic01';
    let ad = false;
    const player = { getVideoData: () => ({ video_id: playerId }), classList: { contains: (name) => ad && name === 'ad-showing' } };
    document.querySelector = (selector) => (selector.startsWith('#movie_player') ? player : null);
    const id = window.__musicApp.songId;
    const named = id();
    window.location.href = 'https://music.youtube.com/';
    const kept = [id(), window.__musicApp.songURL()];
    const media = { muted: true, playbackRate: 1, currentTime: 12, duration: 203.3, buffered: { length: 1, end: () => 203 } };
    on.loadedmetadata({ target: media });
    on.timeupdate({ target: media });
    const whole = window.__events.filter((e) => e.kind === 'ended').map((e) => e.videoId);
    playerId = 'advert00001';
    ad = true;
    const duringAd = id();
    playerId = 'synthetic02';
    ad = false;
    [named, kept, whole, duringAd, id()]
  `, loadDownloadPage());
  assert.deepEqual(JSON.parse(JSON.stringify(result)), ['synthetic01', ['synthetic01', 'https://music.youtube.com/watch?v=synthetic01'],
    ['synthetic01'], 'synthetic01', 'synthetic02']);
});

test('a song the page swapped for its other version keeps the ID asked for', () => {
  const result = vm.runInContext(`
    let playerId = 'otherversion';
    document.querySelector = () => ({ getVideoData: () => ({ video_id: playerId }), classList: { contains: () => false } });
    window.location.href = 'https://music.youtube.com/';
    const first = window.__musicApp.songId();
    playerId = 'synthetic02';
    [first, window.__musicApp.songId()]
  `, loadDownloadPage());
  assert.deepEqual(Array.from(result), ['synthetic01', 'synthetic02']);
});

test('the main page takes its song from the address only', () => {
  const result = loadPage(['core.js'], `
    document.querySelector = () => ({ getVideoData: () => ({ video_id: 'synthetic09' }), classList: { contains: () => false } });
    const before = window.__musicApp.songId();
    window.location.href = 'https://music.youtube.com/library';
    [before, window.__musicApp.songId(), window.__musicApp.songURL()]
  `);
  assert.deepEqual(Array.from(result), ['synthetic01', null, 'https://music.youtube.com/library']);
});

test('the downloader page reports a song its player dropped part way, unless it comes back', () => {
  const result = vm.runInContext(`
    const on = document.listeners;
    const media = { muted: true, playbackRate: 1, currentTime: 59, duration: 203.3, buffered: { length: 1, end: () => 60 } };
    let found = media;
    document.querySelector = (selector) => (selector === 'video, audio' ? found : null);
    on.loadedmetadata({ target: media });
    on.timeupdate({ target: media });
    on.emptied({ target: media });
    window.__timers.pop()[0]();
    const back = window.__events.filter((e) => e.name === 'downloadGaveUp').length;
    on.emptied({ target: media });
    found = { duration: NaN };
    const [fn, ms] = window.__timers.pop();
    fn();
    const gave = window.__events.filter((e) => e.name === 'downloadGaveUp').map((e) => e.detail);
    window.__musicApp.stopDownload = true;
    on.emptied({ target: media });
    [back, ms, gave, window.__timers.length]
  `, loadDownloadPage());
  assert.deepEqual(JSON.parse(JSON.stringify(result)), [0, 3000, [{ videoId: 'synthetic01', position: 59, duration: 203.3 }], 0]);
});

test('the app speed script stays out of the downloader page, so downloads keep 16×', () => {
  const context = vm.createContext({});
  context.window = context;
  vm.runInContext(FAKE_PAGE + "\nwindow.__musicAppConfig = { downloader: true };", context, { filename: 'fake-page.js' });
  for (const file of ['core.js', 'speed.js', 'download.js']) vm.runInContext(read(file), context, { filename: file });
  const result = vm.runInContext(`
    const media = { muted: false, playbackRate: 1, paused: false, ended: false };
    document.listeners.loadedmetadata({ target: media });
    document.listeners.playing({ target: media });
    document.listeners.ratechange({ target: media });
    [media.playbackRate, typeof window.__musicApp.setSpeed]
  `, context);
  assert.deepEqual(Array.from(result), [16, 'undefined']);
  const main = loadPage(['core.js', 'speed.js'], 'typeof window.__musicApp.setSpeed');
  assert.equal(main, 'function', 'the main page keeps the speed setting');
});

test('the downloader script stays out of the main page', () => {
  const events = loadPage(['core.js', 'download.js'], 'Object.keys(document.listeners || {})');
  assert.deepEqual(Array.from(events), []);
});

test('the data saver asks the player for its lowest video quality and logs once', () => {
  const { result: saver } = load(['datasaver.js'], 'MusicAppDataSaver');
  const calls = [];
  const player = {
    setPlaybackQualityRange: (low, high) => calls.push(`range:${low}-${high}`),
    setPlaybackQuality: (quality) => calls.push(`quality:${quality}`),
  };
  assert.equal(saver.lowerQuality(player), true);
  assert.deepEqual(calls, ['range:tiny-tiny', 'quality:tiny']);
  assert.equal(saver.lowerQuality({}), false);
  assert.equal(saver.lowerQuality(null), false);
  assert.equal(saver.lowerQuality({ setPlaybackQuality: () => { throw new Error('no'); } }), false);

  const result = loadPage(['core.js', 'datasaver.js'], `
    const player = { calls: 0, setPlaybackQualityRange() { this.calls += 1; } };
    document.querySelector = (selector) => (selector === '#movie_player' ? player : null);
    document.listeners.loadedmetadata({ target: {} });
    document.listeners.playing({ target: {} });
    [player.calls, window.__events.filter((e) => e.type === 'log').map((e) => e.text)]
  `);
  assert.deepEqual(JSON.parse(JSON.stringify(result)), [2, ['Data saver: video set to the lowest quality']]);
});

test('a seek goes to YouTube\'s player first, then its handler, then the media element', () => {
  const { result: bridge } = load(['bridge.js'], 'MusicAppBridge');
  const calls = [];
  const player = { seekTo: (seconds, allowAhead) => calls.push(`player:${seconds}:${allowAhead}`) };
  const handler = (details) => calls.push(`handler:${details.seekTime}`);
  const element = { currentTime: 0 };
  assert.equal(bridge.seekTo(90, { player, handler, element }), 'player');
  assert.equal(bridge.seekTo(90, { player: {}, handler, element }), 'handler');
  assert.equal(bridge.seekTo(90, { player: { seekTo: () => { throw new Error('no'); } }, element }), 'element');
  assert.equal(element.currentTime, 90);
  assert.equal(bridge.seekTo(90, {}), null);
  assert.deepEqual(calls, ['player:90:true', 'handler:90']);
  assert.equal(bridge.seekLanded(90, 90.4), true);
  assert.equal(bridge.seekLanded(90, 91.5), true, 'played on from there');
  assert.equal(bridge.seekLanded(90, 12), false);
});

test('a seek the player ignores is set on the media element; quick seeks all run, the latest checked', () => {
  const result = loadPage(['core.js', 'background.js', 'bridge.js'], `
    const element = new HTMLMediaElement();
    element.currentTime = 12;
    element.paused = false;
    const asked = [];
    const player = { seekTo: (seconds) => asked.push(seconds), classList: { contains: () => false } };
    Document.prototype.querySelectorAll = function () { return [element]; };
    Document.prototype.querySelector = function (selector) { return selector.includes('movie_player') ? player : null; };
    const timers = [];
    window.setTimeout = (fn) => { timers.push(fn); return timers.length; };
    window.__musicApp.command('seek', 90);
    timers.shift()();
    const afterFirst = element.currentTime;
    window.__musicApp.command('seek', 150);
    window.__musicApp.command('seek', 30);
    element.currentTime = 30.5;
    timers.forEach((fn) => fn());
    const logs = window.__events.filter((e) => e.type === 'log').map((e) => e.text);
    [asked, afterFirst, element.currentTime, logs]
  `);
  assert.deepEqual(JSON.parse(JSON.stringify(result)), [[90, 150, 30], 90, 30.5,
    ['Seek by player did not land; set on the media element']]);
});

test('a landed seek reports the new place at once, not at the next 5 s report', () => {
  const result = loadPage(['core.js', 'background.js', 'bridge.js'], `
    const element = new HTMLMediaElement();
    element.currentTime = 12;
    element.paused = false;
    element.duration = 200;
    Document.prototype.querySelectorAll = function () { return [element]; };
    document.listeners.play();
    element.currentTime = 13;
    document.listeners.play();
    element.currentTime = 90;
    document.listeners.seeked();
    window.__events.filter((e) => e.type === 'state').map((e) => e.position)
  `);
  assert.deepEqual(Array.from(result), [12, 90], 'an unchanged state waits; a seek does not');
});

test('skips: a part is skipped when play runs into it or the parts arrive early in it', () => {
  const { result: skips } = load(['skips.js'], 'MusicAppSkips');
  const parts = [{ start: 0, end: 15 }, { start: 100, end: 120 }];
  assert.equal(skips.pick(parts, 0.2, null, new Set()), 0, 'intro, parts there from the start');
  assert.equal(skips.pick(parts, 6, null, new Set()), 0, 'parts arrived 6 s in');
  assert.equal(skips.pick(parts, 12, null, new Set()), -1, 'too late into the part');
  assert.equal(skips.pick(parts, 100.2, 99.9, new Set()), 1, 'ran into it');
  assert.equal(skips.pick(parts, 105, 40, new Set()), -1, 'seeked into it: plays');
  assert.equal(skips.pick(parts, 106, 105.75, new Set()), -1, 'still playing the seeked part');
  assert.equal(skips.pick(parts, 100.2, 99.9, new Set([1])), -1, 'skipped once already');
  assert.equal(skips.pick(parts, 119.7, 119.4, new Set()), -1, 'nearly over');
  assert.equal(skips.videoIdOf('https://music.youtube.com/watch?v=synthetic1&list=RD1'), 'synthetic1');
  assert.equal(skips.videoIdOf('not a url'), null);
  assert.deepEqual(JSON.parse(JSON.stringify(skips.clean([{ start: 1, end: 3 }, { start: 5, end: 4 }, null, { start: 'x', end: 2 }]))),
    [{ start: 1, end: 3 }]);
});

test('skips: the page seeks past a part of the song playing only, and logs it', () => {
  const { result: skips } = load(['skips.js'], 'MusicAppSkips');
  const listeners = {};
  const doc = {
    querySelector: () => null,
    addEventListener: (type, fn) => { listeners[type] = fn; },
  };
  const win = { document: doc, location: { href: 'https://music.youtube.com/watch?v=synthetic1' } };
  const logs = [];
  const api = { log: (text) => logs.push(text) };
  skips.install(win, api);
  const media = { currentTime: 0.5, duration: 200 };
  const tick = (time) => { media.currentTime = time; listeners.timeupdate({ target: media }); return media.currentTime; };

  assert.equal(tick(0.5), 0.5, 'no parts yet');
  api.setSkips('synthetic1', [{ start: 0, end: 12 }, { start: 190, end: 260 }]);
  assert.equal(tick(1), 12, 'intro skipped');
  assert.equal(tick(12.25), 12.25);
  assert.equal(tick(189.9), 189.9);
  assert.equal(tick(190.1), 200, 'an outro past the end ends the song');
  assert.equal(logs.length, 2);

  win.location.href = 'https://music.youtube.com/watch?v=other00001';
  assert.equal(tick(0.3), 0.3, 'another song: nothing skipped');
  win.location.href = 'https://music.youtube.com/watch?v=synthetic1';
  api.setSkips(null, []);
  assert.equal(tick(0.4), 0.4, 'cleared');
});

test('speed: only the speeds offered, else normal', () => {
  const { result: speed } = load(['speed.js'], 'MusicAppSpeed');
  assert.equal(speed.clean(1.5), 1.5);
  assert.equal(speed.clean('2'), 2);
  assert.equal(speed.clean(3), 1);
  assert.equal(speed.clean(undefined), 1);
});

test('speed: songs play at the speed picked, again after the player resets it, never ads', () => {
  const { result: speed } = load(['speed.js'], 'MusicAppSpeed');
  const listeners = {};
  let adClass = false;
  const media = { playbackRate: 1 };
  const doc = {
    querySelector: () => ({ classList: { contains: (name) => adClass && name === 'ad-showing' } }),
    querySelectorAll: () => [media],
    addEventListener: (type, fn) => { listeners[type] = fn; },
  };
  const logs = [];
  const api = { log: (text) => logs.push(text) };
  speed.install({ document: doc }, api);

  api.setSpeed(1.5);
  assert.equal(media.playbackRate, 1.5, 'the song playing changes at once');
  media.playbackRate = 1;
  listeners.loadedmetadata({ target: media });
  assert.equal(media.playbackRate, 1.5, 'a new song gets it again');

  adClass = true;
  media.playbackRate = 1;
  listeners.playing({ target: media });
  assert.equal(media.playbackRate, 1, 'ads keep their speed');
  adClass = false;

  for (let index = 0; index < speed.MAX_TRIES + 3; index += 1) {
    media.playbackRate = 1;
    listeners.ratechange({ target: media });
  }
  assert.equal(media.playbackRate, 1, 'a player that keeps refusing is left alone');
  assert.equal(logs.length, 1);

  api.setSpeed(1);
  assert.equal(media.playbackRate, 1);
  assert.equal(media.preservesPitch, true, 'the pitch is kept by default');
});

test('speed: sped up and slowed sound lets the pitch follow the speed, songs only', () => {
  const { result: speed } = load(['speed.js'], 'MusicAppSpeed');
  const listeners = {};
  let adClass = false;
  const media = { playbackRate: 1, preservesPitch: true, webkitPreservesPitch: true };
  const doc = {
    querySelector: () => ({ classList: { contains: (name) => adClass && name === 'ad-showing' } }),
    querySelectorAll: () => [media],
    addEventListener: (type, fn) => { listeners[type] = fn; },
  };
  const api = { log: () => {} };
  speed.install({ document: doc }, api);

  api.setSpeed(1.25, false);
  assert.equal(media.playbackRate, 1.25);
  assert.equal(media.preservesPitch, false);
  assert.equal(media.webkitPreservesPitch, false);

  const next = { playbackRate: 1, preservesPitch: true };
  listeners.loadedmetadata({ target: next });
  assert.equal(next.preservesPitch, false, 'a new song follows too');
  assert.equal('webkitPreservesPitch' in next, false, 'no prefixed name is added');

  adClass = true;
  const ad = { playbackRate: 1, preservesPitch: true };
  listeners.playing({ target: ad });
  assert.equal(ad.preservesPitch, true, 'ads are left alone');
  adClass = false;

  api.setSpeed(1.25);
  assert.equal(media.preservesPitch, true, 'no pitch argument keeps the pitch');
});

// Whole-file downloads: a synthetic media address in the shape the page's player asks for.
const MEDIA = 'https://rr1---sn-synthetic.googlevideo.com/videoplayback?expire=1&id=o-synthetic'
  + '&itag=251&mime=audio%2Fwebm&clen=2621440&dur=203.4&sig=AB%3D%3Dcd&range=0-65535&rn=3&rbuf=0&ump=1';

test('wholefile: an audio address becomes a whole-file plan with the signed parts kept as written', () => {
  const { result: whole } = load(['wholefile.js'], 'MusicAppWholeFile');
  const found = whole.plan(MEDIA);
  assert.equal(found.ok, true);
  assert.equal(found.mime, 'audio/webm');
  assert.equal(found.length, 2621440);
  assert.equal(found.duration, 203.4);
  assert.equal(found.base, MEDIA.replace('&range=0-65535&rn=3&rbuf=0&ump=1', ''));
  assert.match(whole.partURL(found.base, 0, 9), /sig=AB%3D%3Dcd&range=0-9$/);
  assert.deepEqual(JSON.parse(JSON.stringify(whole.parts(5, 2))), [[0, 1], [2, 3], [4, 4]]);
  assert.equal(whole.plan(MEDIA.replace('audio%2Fwebm', 'video%2Fwebm')).audio, false, 'video is left alone');
  assert.equal(whole.plan(`${MEDIA}&sabr=1`).reason, 'the page streams with SABR');
  const sabrOnly = 'https://rr1---sn-synthetic.googlevideo.com/videoplayback?expire=1&id=o-synthetic&sabr=1&rn=1';
  assert.deepEqual([whole.plan(sabrOnly).audio, whole.plan(sabrOnly).reason], [true, 'the page streams with SABR'],
    'a SABR request names no format and is still reported');
  assert.equal(whole.plan(MEDIA.replace('&clen=2621440', '')).reason, 'the address gives no file length');
  assert.equal(whole.isMediaRequest('https://music.youtube.com/videoplayback?x=1'), false);
  assert.equal(whole.header(new Uint8Array([0x1a, 0x45, 0xdf, 0xa3, 0, 0, 0, 0])), 'ebml');
  assert.equal(whole.header(new Uint8Array([0, 0, 0, 0x20, 0x66, 0x74, 0x79, 0x70])), 'ftyp');
  assert.equal(whole.header(new Uint8Array([0x3c, 0x68, 0x74, 0x6d, 0x6c, 0x3e, 0, 0])), null, 'an error page');
});

test('wholefile: its take numbers match MusicCore\'s', () => {
  const { result: whole } = load(['wholefile.js'], 'MusicAppWholeFile');
  const swift = readFileSync(new URL('../MusicCore/Sources/MusicCore/OfflineTake.swift', import.meta.url), 'utf8');
  const match = /wholeFileBase = ([\d_]+)/.exec(swift);
  assert.ok(match);
  assert.equal(whole.TAKE_BASE, Number(match[1].replaceAll('_', '')));
});

// A downloader page with a fake fetch that serves `clen` bytes by range (`status` for every
// whole-file part), and a media element of `duration` seconds.
function loadWholeFilePage({ status = 200, duration = 203, wholeFile } = {}) {
  const context = vm.createContext({ btoa });
  context.window = context;
  vm.runInContext(`${FAKE_PAGE}
    window.__musicAppConfig = { downloader: true };
    window.__fetches = [];
    window.setTimeout = (fn) => Promise.resolve().then(fn);
    window.fetch = function fetch(input, init) {
      const url = String(input);
      window.__fetches.push([url, init && init.credentials]);
      const range = /[?&]range=(\\d+)-(\\d+)/.exec(url);
      const size = range ? Number(range[2]) - Number(range[1]) + 1 : 10;
      const bytes = new Uint8Array(size);
      if (range && range[1] === '0') bytes.set([0x1a, 0x45, 0xdf, 0xa3]);
      const whole = !/[?&]rn=/.test(url);
      return Promise.resolve({ ok: !whole || ${status} === 200, status: whole ? ${status} : 200, arrayBuffer: () => Promise.resolve(bytes.buffer) });
    };
    Document.prototype.querySelector = function (selector) {
      return selector === 'video, audio' ? { duration: ${duration} } : null;
    };
  `, context, { filename: 'fake-page.js' });
  for (const file of ['core.js', 'wholefile.js']) vm.runInContext(read(file), context, { filename: file });
  if (wholeFile !== undefined) vm.runInContext(`window.__musicApp.wholeFile = ${wholeFile};`, context);
  return context;
}

async function settle(context) {
  for (let i = 0; i < 50; i += 1) await new Promise((resolve) => setImmediate(resolve));
  return JSON.parse(vm.runInContext('JSON.stringify(window.__events.filter((e) => e.type === "offline"))', context));
}

test('wholefile: the page\'s audio request starts one whole-file fetch, sent in order as one take', async () => {
  const context = loadWholeFilePage();
  const result = vm.runInContext(`
    const own = window.fetch('${MEDIA}', { credentials: 'include' });
    window.fetch('${MEDIA}', { credentials: 'include' });
    window.fetch('${MEDIA.replace('audio%2Fwebm', 'video%2Fwebm')}');
    [typeof own.then, window.fetch.name, window.fetch.toString()]
  `, context);
  assert.deepEqual(Array.from(result.slice(0, 2)), ['function', 'fetchWatched']);
  assert.match(result[2], /function fetch/, 'looks like the page\'s fetch');
  const messages = await settle(context);
  const kinds = messages.map((m) => m.kind);
  assert.equal(kinds.filter((k) => k === 'wholeFileStart').length, 1, 'once per song');
  assert.equal(kinds.at(-1), 'wholeFileDone');
  const chunks = messages.filter((m) => m.kind === 'chunk');
  assert.equal(chunks.length, 10, '2 MB then 0.5 MB, 256 KB per message');
  assert.deepEqual(chunks.map((c) => c.index), [...Array(10).keys()]);
  assert.deepEqual([chunks[0].box, chunks[1].box], ['ebml', 'part']);
  assert.ok(chunks.every((c) => c.take === 1000000 && c.videoId === 'synthetic01' && c.mime === 'audio/webm'));
  const bytes = chunks.reduce((sum, c) => sum + Buffer.from(c.data, 'base64').length, 0);
  assert.equal(bytes, 2621440);
  const ranges = vm.runInContext('window.__fetches.filter(([u]) => !/[?&]rn=/.test(u))', context);
  assert.deepEqual(JSON.parse(JSON.stringify(ranges)).map(([u, c]) => [/range=([\d-]+)$/.exec(u)[1], c]),
    [['0-2097151', 'include'], ['2097152-2621439', 'include']]);
});

test('wholefile: a refused range, another song\'s length or the switch off leave the song to play through', async () => {
  const refused = await settle((() => { const c = loadWholeFilePage({ status: 403 }); vm.runInContext(`window.fetch('${MEDIA}')`, c); return c; })());
  assert.deepEqual(refused.filter((m) => m.kind === 'wholeFileFailed').map((m) => m.reason), ['YouTube answered 403']);
  const other = await settle((() => { const c = loadWholeFilePage({ duration: 30 }); vm.runInContext(`window.fetch('${MEDIA}')`, c); return c; })());
  assert.match(other.at(-1).reason, /^not this song/);
  const off = await settle((() => { const c = loadWholeFilePage({ wholeFile: false }); vm.runInContext(`window.fetch('${MEDIA}')`, c); return c; })());
  assert.deepEqual(off, []);
  const sabr = await settle((() => { const c = loadWholeFilePage(); vm.runInContext(`window.fetch('${MEDIA}&sabr=1')`, c); return c; })());
  assert.deepEqual(sabr.map((m) => [m.kind, m.reason]), [['wholeFileFailed', 'the page streams with SABR']]);
});

test('wholefile: the script stays out of the main page', () => {
  const name = loadPage(['core.js', 'wholefile.js'], 'typeof window.fetch');
  assert.equal(name, 'undefined');
});

// The SABR fetch: googlevideo's stream client (sabrlib.js) against a fake stream that sends an
// init segment (a WebM header, 1 KB) and two media segments (2 KB each) over two requests.
const SABR_NEEDS = { TextDecoder, TextEncoder, ReadableStream, ByteLengthQueuingStrategy, URL, URLSearchParams, performance, AbortController, atob, btoa };
const SABR_URL = 'https://rr1---sn-synthetic.googlevideo.com/videoplayback?expire=1&id=o-synthetic&sabr=1';
const sabrPlayer = () => ({
  playabilityStatus: { status: 'OK' },
  videoDetails: { videoId: 'synthetic01' },
  streamingData: {
    serverAbrStreamingUrl: `${SABR_URL}&scrambled=1`,
    adaptiveFormats: [
      { itag: 140, mimeType: 'audio/mp4; codecs="mp4a.40.2"', bitrate: 140000, lastModified: '1700000000000000', contentLength: '9000', approxDurationMs: '4000', audioQuality: 'AUDIO_QUALITY_MEDIUM', audioChannels: 2 },
      { itag: 251, mimeType: 'audio/webm; codecs="opus"', bitrate: 130000, lastModified: '1700000000000000', contentLength: '5120', approxDurationMs: '4000', audioQuality: 'AUDIO_QUALITY_MEDIUM', audioChannels: 2 },
      { itag: 248, mimeType: 'video/webm; codecs="vp9"', bitrate: 900000, lastModified: '1700000000000000', qualityLabel: '1080p', width: 1920, height: 1080 },
    ],
  },
  playerConfig: { mediaCommonConfig: { mediaUstreamerRequestConfig: { videoPlaybackUstreamerConfig: 'CgIICQ' } } },
});

// The page's own first SABR request body: its client and proof-of-origin token.
const SABR_BODY = `window.MusicAppSabrLib.VideoPlaybackAbrRequest.encode({
  initializationFormatIds: [], bufferedRanges: [], partialSegments: [], selectedAudioFormatIds: [],
  selectedVideoFormatIds: [], selectedCaptionFormatIds: [], ssapPlaybackInfos: [], field1000: [],
  videoPlaybackUstreamerConfig: new Uint8Array([9, 9]),
  streamerContext: { clientInfo: { clientName: 67, clientVersion: '1.20261201' }, poToken: new Uint8Array([1, 2, 3]), sabrContexts: [], unsentSabrContexts: [] },
}).finish()`;

function loadSabrPage({ player = sabrPlayer(), wholeFile, duration = 4 } = {}) {
  const context = vm.createContext({ ...SABR_NEEDS, __setTimeout: setTimeout, __clearTimeout: clearTimeout });
  context.window = context;
  vm.runInContext(`${FAKE_PAGE}
    window.__musicAppConfig = { downloader: true };
    // The stream client needs working timers.
    window.setTimeout = (fn, ms) => window.__setTimeout(fn, ms === 250 ? 1 : ms);
    window.clearTimeout = window.__clearTimeout;
    window.__fetches = [];
    window.__duration = ${duration};
    Document.prototype.querySelector = (selector) => (selector === 'video, audio' ? { duration: window.__duration } : null);
    // The page's own request comes first and gets nothing; the fetch's then get UMP replies.
    window.fetch = function fetch(input, init) {
      const url = String(input && input.url || input);
      window.__fetches.push({ url, credentials: init && init.credentials, headers: init && init.headers, body: init && init.body });
      const test = window.__fetches.length > 1;
      const L = window.MusicAppSabrLib;
      const buffer = new L.CompositeBuffer();
      const writer = new L.UmpWriter(buffer);
      const formatId = { itag: 251, lastModified: '1700000000000000' };
      const segment = (headerId, size, fields) => {
        writer.write(L.UMPPartId.MEDIA_HEADER, L.MediaHeader.encode(Object.assign(
          { headerId, videoId: 'synthetic01', itag: 251, lmt: '1700000000000000', formatId, contentLength: String(size) }, fields)).finish());
        writer.write(L.UMPPartId.MEDIA, new Uint8Array([headerId, ...(fields.isInitializationSegment ? [0x1a, 0x45, 0xdf, 0xa3] : []), ...new Array(size - (fields.isInitializationSegment ? 4 : 0)).fill(headerId)]));
        writer.write(L.UMPPartId.MEDIA_END, new Uint8Array([headerId]));
      };
      const rn = Number((/[?&]rn=(\\d+)/.exec(url) || [])[1]);
      if (test && rn === 0) {
        writer.write(L.UMPPartId.FORMAT_INITIALIZATION_METADATA, L.FormatInitializationMetadata.encode({
          videoId: 'synthetic01', formatId, endTimeMs: '4000', endSegmentNum: '2', mimeType: 'audio/webm; codecs="opus"' }).finish());
        segment(0, 1024, { isInitializationSegment: true });
        segment(1, 2048, { segmentNum: 1, startMs: '0', durationMs: '2000' });
      } else if (test && rn === 1) {
        segment(2, 2048, { segmentNum: 2, startMs: '2000', durationMs: '2000' });
      }
      let size = 0;
      for (const chunk of buffer.chunks) size += chunk.length;
      const bytes = new Uint8Array(size);
      let at = 0;
      for (const chunk of buffer.chunks) { bytes.set(chunk, at); at += chunk.length; }
      const body = new ReadableStream({ start(controller) { if (size) controller.enqueue(bytes); controller.close(); } });
      return Promise.resolve({ ok: true, status: 200, headers: { get: () => 'application/vnd.yt-ump' }, body, arrayBuffer: () => Promise.resolve(bytes.buffer) });
    };
  `, context, { filename: 'fake-page.js' });
  for (const file of ['core.js', 'adprune.js', 'sabrlib.js', 'sabrtest.js', 'wholefile.js']) vm.runInContext(read(file), context, { filename: file });
  if (wholeFile !== undefined) vm.runInContext(`window.__musicApp.wholeFile = ${wholeFile};`, context);
  if (player) vm.runInContext(`JSON.parse(${JSON.stringify(JSON.stringify(player))})`, context);
  return context;
}

// The messages to Swift, once the fetch is done or given up.
async function sabrMessages(context) {
  const ended = 'window.__events.some((e) => e.kind === "wholeFileDone" || e.kind === "wholeFileFailed")';
  for (let i = 0; i < 2000 && !vm.runInContext(ended, context); i += 1) await new Promise((resolve) => setTimeout(resolve, 1));
  return JSON.parse(vm.runInContext('JSON.stringify(window.__events.filter((e) => e.type === "offline"))', context));
}
const openSabr = (context, then = '') => vm.runInContext(
  `window.fetch('${SABR_URL}&rn=1', { method: 'POST', credentials: 'include', body: ${SABR_BODY} }); ${then}`, context);

test('adprune keeps the download page\'s last player responses by song, through JSON.parse', () => {
  const context = vm.createContext({});
  context.window = context;
  vm.runInContext(`${FAKE_PAGE} window.__musicAppConfig = { downloader: true };`, context);
  for (const file of ['core.js', 'adprune.js']) vm.runInContext(read(file), context, { filename: file });
  const response = (id) => JSON.stringify({ playerResponse: { videoDetails: { videoId: id }, streamingData: { adaptiveFormats: [] } } });
  const ids = vm.runInContext(`
    for (const id of ['a', 'b', 'c', 'd', 'e', 'b']) JSON.parse(${JSON.stringify(response('ID'))}.replace('ID', id));
    JSON.parse('{"videoDetails":{"videoId":"f"}}');
    [...window.__musicApp.playerResponses.keys()]
  `, context);
  assert.deepEqual(Array.from(ids), ['c', 'd', 'e', 'b'], 'the last four with streaming data, latest last');
  const main = loadPage(['core.js', 'adprune.js'], 'window.__musicApp.playerResponses');
  assert.equal(main, undefined, 'the main page keeps none');
});

test('sabrtest: picks plain Opus first, in the song\'s own language', () => {
  const { result: sabr } = load(['sabrtest.js'], 'MusicAppSabr');
  const formats = [
    { itag: 140, mimeType: 'audio/mp4', bitrate: 140000 },
    { itag: 251, mimeType: 'audio/webm; codecs="opus"', bitrate: 130000 },
    { itag: 774, mimeType: 'audio/webm; codecs="opus"', bitrate: 160000, isDrc: true },
    { itag: 252, mimeType: 'audio/webm; codecs="opus"', bitrate: 170000, isAutoDubbed: true },
  ];
  assert.equal(sabr.pick(formats).itag, 251);
  assert.equal(sabr.pick([formats[2]]).itag, 774, 'a compressed copy when nothing else is there');
});

test('sabrtest: the page\'s SABR request fetches the whole song as one whole-file take', async () => {
  const context = loadSabrPage();
  openSabr(context);
  const messages = await sabrMessages(context);
  assert.deepEqual(messages.map((m) => m.kind), ['wholeFileStart', 'chunk', 'wholeFileProgress', 'wholeFileDone']);
  assert.ok(messages.every((m) => m.take === 1000000 && m.videoId === 'synthetic01'));
  assert.deepEqual([messages[0].bytes, messages[3].bytes, messages[2].fraction], [5120, 5120, 1]);
  const [, chunk] = messages;
  assert.deepEqual([chunk.index, chunk.box, chunk.mime], [0, 'ebml', 'audio/webm; codecs="opus"']);
  const bytes = Buffer.from(chunk.data, 'base64');
  assert.deepEqual([bytes.length, bytes[0], bytes[1023], bytes[1024], bytes[3071], bytes[3072], bytes[5119]],
    [5120, 0x1a, 0, 1, 1, 2, 2], 'the header, then both segments in order');
  const sent = vm.runInContext(`window.__fetches.slice(1).map((f) => {
    const request = window.MusicAppSabrLib.VideoPlaybackAbrRequest.decode(f.body);
    return [f.credentials + (f.headers ? ' with headers' : ''), Array.from(request.streamerContext.poToken), request.streamerContext.clientInfo.clientName,
      request.selectedAudioFormatIds[0].itag, request.clientAbrState.playerTimeMs];
  })`, context);
  assert.deepEqual(JSON.parse(JSON.stringify(sent)), [['include', [1, 2, 3], 67, 251, '0'], ['include', [1, 2, 3], 67, 251, '2000']],
    'the page\'s own token and credentials; the second asks from where the first ended');
  assert.equal(vm.runInContext('window.__fetches.some((f) => /scrambled/.test(f.url))', context), false,
    'the page\'s own address, not the player response\'s');
});

test('sabrtest: reads the body of a Request, copied before the page\'s fetch uses it up', async () => {
  const context = loadSabrPage();
  vm.runInContext(`
    const body = ${SABR_BODY};
    const request = { url: '${SABR_URL}&rn=1', credentials: 'include', copies: 0, used: false,
      clone() {
        if (this.used) throw new TypeError('used');
        this.copies += 1;
        return { arrayBuffer: () => Promise.resolve(body.slice().buffer) };
      } };
    window.__request = request;
    window.fetch(request);
    request.used = true;
  `, context);
  assert.equal((await sabrMessages(context)).at(-1).kind, 'wholeFileDone');
  assert.deepEqual(Array.from(vm.runInContext('[window.__request.copies, window.__fetches[1].credentials]', context)), [1, 'include']);
});

// `run` against a stream that gives `parts` and then nothing more.
function runSabr(parts, { status = 0, length = 4096, send = () => true, stopped = () => false } = {}) {
  const { result: sabr } = load(['sabrtest.js'], 'MusicAppSabr');
  let end = () => {};
  const handlers = {};
  const timers = [];
  class SabrStream {
    on(name, fn) { handlers[name] = fn; }
    start() {
      const left = parts.map((value) => ({ done: false, value }));
      const read = () => (left.length ? Promise.resolve(left.shift()) : new Promise((resolve) => {
        end = resolve;
        if (status) handlers.streamProtectionStatusUpdate({ status });
        setImmediate(() => timers.filter((t) => t && t.ms === sabr.QUIET_MS).at(-1).fn());
      }));
      return { audioStream: { getReader: () => ({ read }) } };
    }
    abort() { end({ done: true }); }
  }
  return sabr.run({ SabrStream, EnabledTrackTypes: {} }, { audio: { contentLength: String(length) }, formats: [] }, {
    videoId: 'synthetic01', fetchFn: null, now: () => 0, stopped, send,
    setTimer: (fn, ms) => timers.push({ fn, ms }) - 1, clearTimer: (id) => { timers[id] = null; },
  });
}

test('sabrtest: a song that does not all come fails, and says when YouTube holds the rest back', async () => {
  assert.match((await runSabr([new Uint8Array(1024)], { status: 2 })).error, /^YouTube holds the rest back .*\(status 2\), after 1 of 4 KB$/);
  const quiet = await runSabr([new Uint8Array(1024)]);
  assert.deepEqual([quiet.error, quiet.bytes], ['nothing more came, after 1 of 4 KB', 1024]);
});

test('sabrtest: bytes go on in order, 256 KB or more at a time, and stop when refused', async () => {
  const piece = (value) => new Uint8Array(200 * 1024).fill(value);
  const sent = [];
  await runSabr([piece(1), piece(2), piece(3)], { length: 600 * 1024, send: (bytes) => { sent.push([bytes.length / 1024, bytes[0], bytes.at(-1)]); return true; } });
  assert.deepEqual(sent, [[400, 1, 2]], 'the rest waits until the song is known to be whole');
  assert.match((await runSabr([piece(1), piece(2)], { length: 600 * 1024, send: () => false })).error, /^the answer is not a media file/);
});

test('sabrtest: a short song, another song or a page that moved on leaves the song to play through', async () => {
  const last = async (context, then) => {
    openSabr(context, then);
    const messages = await sabrMessages(context);
    assert.equal(messages.some((m) => m.kind === 'wholeFileDone'), false);
    return messages.at(-1);
  };
  const player = sabrPlayer();
  player.streamingData.adaptiveFormats[1].contentLength = '6144';
  const short = await last(loadSabrPage({ player }));
  assert.deepEqual([short.kind, short.take, short.reason], ['wholeFileFailed', 1000000, '5 of 6 KB came']);
  const other = sabrPlayer();
  other.videoDetails.lengthSeconds = '30';
  assert.match((await last(loadSabrPage({ player: other }))).reason, /^not this song \(4 s; the song is 30 s\)$/);
  assert.match((await last(loadSabrPage(), 'window.__musicApp.stopDownload = true;')).reason, /^the download was stopped/);
});

test('sabrtest: a song is fetched whole after the page goes on to the next one, or plays to its end', async () => {
  for (const then of ["window.location.href = 'https://music.youtube.com/watch?v=synthetic02';", "window.__musicApp.stopDownload = 'ended';"]) {
    const context = loadSabrPage({ duration: 30 });
    openSabr(context, then);
    const messages = await sabrMessages(context);
    const done = messages.at(-1);
    assert.deepEqual([messages[0].free, done.kind, done.videoId, done.duration], [true, 'wholeFileDone', 'synthetic01', 4]);
  }
});

test('api: only the song started last may load its page when the in-page move fails', () => {
  const context = vm.createContext({ TextEncoder, URL, URLSearchParams });
  context.window = context;
  vm.runInContext(`${FAKE_PAGE}
    window.__timers = [];
    window.setTimeout = (fn) => window.__timers.push(fn);
  `, context);
  for (const file of ['core.js', 'api.js']) vm.runInContext(read(file), context, { filename: file });
  const [before, first, second] = vm.runInContext(`
    const start = String(window.location.href);
    window.__musicApp.play({ videoId: 'synthetic08' });
    window.__musicApp.play({ videoId: 'synthetic09' });
    const [one, two] = window.__timers.slice(-2);
    one();
    const kept = String(window.location.href);
    two();
    [start, kept, String(window.location.href)]
  `, context);
  assert.equal(first, before, 'the page went on to another song, so nothing is loaded for the first');
  assert.match(second, /v=synthetic09/);
});

test('wholefile: a request of the song the page is leaving does not count for the next one', async () => {
  const context = loadSabrPage();
  vm.runInContext(`window.fetch('${SABR_URL.replace('o-synthetic', 'o-before')}&rn=9', { method: 'POST', body: ${SABR_BODY} })`, context);
  for (let i = 0; i < 20; i += 1) await new Promise((resolve) => setImmediate(resolve));
  assert.equal(vm.runInContext('window.__events.length', context), 0);
  openSabr(context);
  assert.equal((await sabrMessages(context)).at(-1).kind, 'wholeFileDone');
});

test('sabrtest: without the player response, the body or the switch it does not run', async () => {
  const reason = async (context, body) => {
    vm.runInContext(`window.fetch('${SABR_URL}&rn=1', { method: 'POST'${body} })`, context);
    return (await sabrMessages(context)).map((m) => [m.kind, m.reason]);
  };
  const body = `, body: ${SABR_BODY}`;
  assert.deepEqual(await reason(loadSabrPage(), ''), [['wholeFileFailed', 'the SABR request had no body to read']]);
  for (const off of [loadSabrPage({ wholeFile: false }), loadSabrPage({ player: null })]) {
    openSabr(off);
    for (let i = 0; i < 20; i += 1) await new Promise((resolve) => setImmediate(resolve));
    assert.equal(vm.runInContext('window.__events.length', off), 0);
  }
});

test('sabrtest: the scripts stay out of the main page', () => {
  const kinds = loadPage(['core.js', 'sabrlib.js', 'sabrtest.js'], '[typeof window.__musicApp.sabrFetch, typeof MusicAppSabr]');
  assert.deepEqual(Array.from(kinds), ['undefined', 'object']);
});
