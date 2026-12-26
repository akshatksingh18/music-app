// Removes ad entries from YouTube player responses before the page reads them, so the player
// never schedules an ad. Covers JSON.parse, Response.json, XHR JSON and ytInitialPlayerResponse.
const MusicAppPrune = (() => {
  'use strict';
  const AD_KEYS = ['adPlacements', 'playerAds', 'adSlots'];

  function looksLikePlayerResponse(value) {
    return Boolean(value) && typeof value === 'object' && !Array.isArray(value) &&
      ('playabilityStatus' in value || 'streamingData' in value || 'videoDetails' in value);
  }

  // Deletes ad keys from a player response, one nested under `playerResponse`, or one inside a
  // short array of responses. Returns how many keys it removed.
  function pruneAds(value, depth = 0) {
    if (!value || typeof value !== 'object' || depth > 3) return 0;
    let removed = 0;
    if (Array.isArray(value)) {
      for (const item of value) removed += pruneAds(item, depth + 1);
      return removed;
    }
    if (looksLikePlayerResponse(value)) {
      for (const key of AD_KEYS) {
        if (key in value) {
          delete value[key];
          removed += 1;
        }
      }
    }
    if (value.playerResponse && typeof value.playerResponse === 'object') {
      removed += pruneAds(value.playerResponse, depth + 1);
    }
    return removed;
  }

  // Keeps the latest player responses (with their streaming data) by song, the last `KEEP`, for
  // the download page's SABR fetch (sabrtest.js): its audio formats and stream address.
  const KEEP = 4;
  function remember(store, value, depth = 0) {
    if (!value || typeof value !== 'object' || depth > 3) return;
    if (Array.isArray(value)) {
      for (const item of value) remember(store, item, depth + 1);
      return;
    }
    const videoId = value.videoDetails && value.videoDetails.videoId;
    if (typeof videoId === 'string' && value.streamingData && typeof value.streamingData === 'object') {
      store.delete(videoId);
      store.set(videoId, value);
      while (store.size > KEEP) store.delete(store.keys().next().value);
    }
    if (value.playerResponse && typeof value.playerResponse === 'object') remember(store, value.playerResponse, depth + 1);
  }

  function install(win, api) {
    // Only the download page keeps them; the main page has no use for them.
    const store = win.__musicAppConfig && win.__musicAppConfig.downloader ? new Map() : null;
    if (store) api.playerResponses = store;
    const report = (count, source) => {
      if (count > 0) api.event('adDataRemoved', { count, source });
    };
    const prune = (value, source) => {
      try {
        report(pruneAds(value), source);
        if (store) remember(store, value);
      } catch (_) {
        // A frozen or exotic object: leave it as it is.
      }
      return value;
    };

    const parse = win.JSON.parse;
    win.JSON.parse = api.disguise(function parseWithoutAds(text, reviver) {
      return prune(parse.call(this, text, reviver), 'parse');
    }, parse);

    const ResponseClass = win.Response;
    if (ResponseClass && ResponseClass.prototype && ResponseClass.prototype.json) {
      const json = ResponseClass.prototype.json;
      ResponseClass.prototype.json = api.disguise(function jsonWithoutAds() {
        return json.call(this).then((value) => prune(value, 'fetch'));
      }, json);
    }

    const XHR = win.XMLHttpRequest;
    const responseDescriptor = XHR && Object.getOwnPropertyDescriptor(XHR.prototype, 'response');
    if (responseDescriptor && responseDescriptor.get) {
      const getResponse = responseDescriptor.get;
      Object.defineProperty(XHR.prototype, 'response', {
        configurable: true,
        enumerable: responseDescriptor.enumerable,
        get: api.disguise(function response() {
          const value = getResponse.call(this);
          return this.responseType === 'json' ? prune(value, 'xhr') : value;
        }, getResponse),
      });
    }

    let initial;
    Object.defineProperty(win, 'ytInitialPlayerResponse', {
      configurable: true,
      get() {
        return initial;
      },
      set(value) {
        initial = prune(value, 'initial');
      },
    });
  }

  return { AD_KEYS, KEEP, looksLikePlayerResponse, pruneAds, remember, install };
})();

if (typeof window !== 'undefined' && window.__musicApp) {
  MusicAppPrune.install(window, window.__musicApp);
}
