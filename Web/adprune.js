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

  function install(win, api) {
    const report = (count, source) => {
      if (count > 0) api.event('adDataRemoved', { count, source });
    };
    const prune = (value, source) => {
      try {
        report(pruneAds(value), source);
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

  return { AD_KEYS, looksLikePlayerResponse, pruneAds, install };
})();

if (typeof window !== 'undefined' && window.__musicApp) {
  MusicAppPrune.install(window, window.__musicApp);
}
