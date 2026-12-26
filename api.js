// Lets the app's own screens use YouTube Music through the page: API requests signed with the
// page's session (the same browse, search, next and search-suggestion calls the page makes itself), starting
// songs and lists, and playing the app's queued song in place of the page's next one. Account sync
// (Settings, approved) also writes what the website's own buttons write: likes, saved lists and
// the account's copies of phone playlists.
const MusicAppApi = (() => {
  'use strict';
  const ORIGIN = 'https://music.youtube.com';
  const ENDPOINTS = new Set([
    'browse', 'search', 'next', 'music/get_search_suggestions',
    'like/like', 'like/removelike', 'playlist/create', 'browse/edit_playlist', 'playlist/delete',
  ]);
  // How close to the end of a song the app's queued song takes over (seconds).
  const HANDOFF_SECONDS = 0.8;

  function cookieValue(cookies, name) {
    for (const part of String(cookies || '').split(';')) {
      const index = part.indexOf('=');
      if (index > 0 && part.slice(0, index).trim() === name) return part.slice(index + 1).trim();
    }
    return null;
  }

  async function sha1Hex(text, subtle) {
    const digest = await subtle.digest('SHA-1', new TextEncoder().encode(text));
    return Array.from(new Uint8Array(digest), (byte) => byte.toString(16).padStart(2, '0')).join('');
  }

  // The header YouTube's own web apps send with signed-in API calls; null when signed out.
  async function authorization(cookies, origin, nowMs, subtle) {
    const sid = cookieValue(cookies, 'SAPISID') || cookieValue(cookies, '__Secure-3PAPISID');
    if (!sid) return null;
    const seconds = Math.floor(nowMs / 1000);
    return `SAPISIDHASH ${seconds}_${await sha1Hex(`${seconds} ${sid} ${origin}`, subtle)}`;
  }

  function pageConfig(win) {
    const config = win.ytcfg;
    const get = (key) => {
      if (!config) return undefined;
      if (typeof config.get === 'function') return config.get(key);
      return config.data_ ? config.data_[key] : undefined;
    };
    return {
      context: get('INNERTUBE_CONTEXT'),
      key: get('INNERTUBE_API_KEY'),
      clientName: get('INNERTUBE_CONTEXT_CLIENT_NAME'),
      clientVersion: get('INNERTUBE_CLIENT_VERSION'),
      loggedIn: Boolean(get('LOGGED_IN')),
    };
  }

  // A page address that plays the target, for when in-page navigation does not happen.
  function watchPath(target) {
    const query = [];
    if (target.videoId) query.push(`v=${encodeURIComponent(target.videoId)}`);
    if (target.playlistId) query.push(`list=${encodeURIComponent(target.playlistId)}`);
    return `/watch?${query.join('&')}`;
  }

  function endpointFor(target) {
    if (target.videoId) {
      const watch = { videoId: target.videoId };
      if (target.playlistId) watch.playlistId = target.playlistId;
      if (target.params) watch.params = target.params;
      return { watchEndpoint: watch };
    }
    const list = { playlistId: target.playlistId };
    if (target.params) list.params = target.params;
    return { watchPlaylistEndpoint: list };
  }

  function install(win, api) {
    const doc = win.document;

    api.loggedIn = () => pageConfig(win).loggedIn;

    // Returns the response text; Swift parses it.
    api.request = async (endpoint, body) => {
      if (!ENDPOINTS.has(endpoint)) throw new Error(`Unknown endpoint ${endpoint}`);
      if (win.location.origin !== ORIGIN) throw new Error('The YouTube Music page is not open');
      const config = pageConfig(win);
      if (!config.context) throw new Error('YouTube Music is still loading');
      const headers = { 'Content-Type': 'application/json', 'X-Goog-AuthUser': '0', 'X-Origin': ORIGIN };
      if (config.clientName) headers['X-Youtube-Client-Name'] = String(config.clientName);
      if (config.clientVersion) headers['X-Youtube-Client-Version'] = String(config.clientVersion);
      const auth = await authorization(doc.cookie, ORIGIN, Date.now(), win.crypto.subtle);
      if (auth) headers.Authorization = auth;
      const key = config.key ? `&key=${encodeURIComponent(config.key)}` : '';
      const response = await win.fetch(`/youtubei/v1/${endpoint}?prettyPrint=false${key}`, {
        method: 'POST',
        credentials: 'include',
        headers,
        body: JSON.stringify(Object.assign({}, body || {}, { context: config.context })),
      });
      const text = await response.text();
      if (!response.ok) throw new Error(`YouTube Music answered ${response.status}`);
      return text;
    };

    // Starts a song or list the way a tap in the page would; reloads the page if that fails
    // (not when another one was started meanwhile).
    let plays = 0;
    api.play = (target) => {
      if (!target || (!target.videoId && !target.playlistId)) return false;
      plays += 1;
      const play = plays;
      const started = () => {
        const href = String(win.location.href);
        return target.videoId ? href.includes(`v=${target.videoId}`) || api.songId() === target.videoId : href.includes(`list=${target.playlistId}`);
      };
      const app = doc.querySelector('ytmusic-app');
      if (app) {
        app.dispatchEvent(new win.CustomEvent('yt-navigate', {
          bubbles: true, composed: true, detail: { endpoint: endpointFor(target) },
        }));
      }
      win.setTimeout(() => {
        if (play !== plays || started()) return;
        api.log('In-page navigation did not start the song; loading its page');
        win.location.href = watchPath(target);
      }, app ? 2500 : 0);
      return true;
    };

    // The app's queued song, played in place of the page's next one.
    api.upNext = null;
    api.setUpNext = (target) => {
      api.upNext = target && target.videoId ? target : null;
    };
    api.takeUpNext = () => {
      const target = api.upNext;
      if (!target) return false;
      api.upNext = null;
      api.event('upNextStarted', target.videoId);
      // The page ignores being asked for the song it already plays: start that one over.
      const media = doc.querySelector('video');
      if (media && target.videoId === api.songId()) {
        media.currentTime = 0;
        media.play().catch(() => {});
      } else {
        api.play(target);
      }
      return true;
    };

    const adPlaying = () => Boolean(doc.querySelector('.ad-showing, .ad-interrupting'));
    doc.addEventListener('timeupdate', (event) => {
      const media = event.target;
      const again = Boolean(api.repeatMode && api.repeatMode() === 'one');
      if ((!api.upNext && !again) || !media || !Number.isFinite(media.duration) || media.duration <= 0) return;
      if (media.duration - media.currentTime > HANDOFF_SECONDS || adPlaying()) return;
      if (again) {
        // Before the end, where the page would move on to its next song.
        media.currentTime = 0;
        const playing = media.play && media.play();
        if (playing && playing.catch) playing.catch(() => {});
        return;
      }
      api.takeUpNext();
    }, true);
  }

  return { cookieValue, authorization, watchPath, endpointFor, install };
})();

if (typeof window !== 'undefined' && window.__musicApp) {
  MusicAppApi.install(window, window.__musicApp);
}
