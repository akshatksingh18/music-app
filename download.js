// Runs only in the downloader's hidden page: plays the song muted and as fast as the player
// lets it (offline.js copies the audio as it arrives), keeps it going, and tells Swift the speed
// reached and when the song is all here: as soon as its buffer reaches the end of the song, without
// waiting for the last of it to play. A player that gives a song up part way (YouTube holds back
// all but the first minute until it has verified the page) is reported, so Swift tries again at
// once. The player may set its own speed back; after a few tries the downloader settles for a
// slower one, for that song only.
const MusicAppDownload = (() => {
  'use strict';
  const RATES = [16, 8, 4, 2, 1];
  const MAX_RESETS = 3;
  // The buffer counts as reaching the end of the song this close to it (seconds).
  const END_SLACK = 1;
  // A song the player dropped is given up when it has not come back after this long.
  const GIVE_UP_MS = 3000;

  // Whether the media buffer reaches the end of the song.
  function bufferedWhole(media) {
    const { buffered, duration } = media;
    if (!Number.isFinite(duration) || duration <= 0 || !buffered || !buffered.length) return false;
    return buffered.end(buffered.length - 1) >= duration - END_SLACK;
  }

  // The next speed down after the player kept refusing `rate`.
  function lower(rate) {
    const index = RATES.indexOf(rate);
    return index < 0 || index === RATES.length - 1 ? 1 : RATES[index + 1];
  }

  // iOS lets one audible page play: a moment of sound here stops the song Akshat is listening to.
  // So every play starts muted, an ad's too, and nothing the page does unmutes it.
  function silence(win, api) {
    const proto = win.HTMLMediaElement.prototype;
    const muted = Object.getOwnPropertyDescriptor(proto, 'muted');
    if (muted && muted.set) {
      Object.defineProperty(proto, 'muted', {
        ...muted,
        set: api.disguise(function setMuted() { muted.set.call(this, true); }, muted.set),
      });
    }
    const nativePlay = proto.play;
    // Not called `play`: a named function expression sees its own name.
    proto.play = api.disguise(function silentPlay() {
      this.muted = true;
      return nativePlay.apply(this, arguments);
    }, nativePlay);
  }

  function install(win, api) {
    silence(win, api);
    const doc = win.document;
    let target = RATES[0];
    let resets = 0;
    let reported = null;
    // The song loaded: its ID, length, the furthest it played, and whether all of it came.
    let song = null;
    const currentId = () => api.songId();

    const adShowing = () => {
      const player = doc.querySelector('#movie_player, .html5-video-player');
      return Boolean(player && (player.classList.contains('ad-showing') || player.classList.contains('ad-interrupting')));
    };

    const apply = (media) => {
      if (!media || adShowing()) return;
      if (!media.muted) media.muted = true;
      if (media.playbackRate !== target) {
        try {
          media.playbackRate = target;
        } catch (_) {
          target = lower(target);
        }
      }
    };

    const report = (media) => {
      if (!media || adShowing() || media.paused) return;
      const rate = media.playbackRate;
      if (rate === reported) return;
      reported = rate;
      api.event('downloadRate', rate);
    };

    doc.addEventListener('loadedmetadata', (event) => {
      // Each song tries the top speed again: one that refused it slows no other.
      target = RATES[0];
      resets = 0;
      reported = null;
      const media = event.target;
      const videoId = currentId();
      if (!adShowing() && videoId && !(song && song.videoId === videoId && song.whole)) {
        song = { videoId, duration: media.duration || 0, position: 0, whole: false };
      }
      apply(media);
    }, true);
    const follow = (event) => {
      const media = event.target;
      if (!song || song.whole || api.stopDownload || adShowing() || currentId() !== song.videoId) return;
      song.position = Math.max(song.position, media.currentTime || 0);
      if (!bufferedWhole(media)) return;
      song.whole = true;
      api.post({ type: 'offline', kind: 'ended', videoId: song.videoId, position: song.position });
    };
    doc.addEventListener('timeupdate', follow, true);
    doc.addEventListener('progress', follow, true);
    // The player dropped the song before all of it came, and went on to another or stopped.
    doc.addEventListener('emptied', () => {
      const left = song;
      if (!left || left.whole || left.position <= 0 || api.stopDownload) return;
      win.setTimeout(() => {
        const media = doc.querySelector('video, audio');
        const back = currentId() === left.videoId && media && media.duration > 0;
        if (left.whole || back || api.stopDownload) return;
        api.event('downloadGaveUp', { videoId: left.videoId, position: left.position, duration: left.duration });
      }, GIVE_UP_MS);
    }, true);
    doc.addEventListener('playing', (event) => {
      // After the end, the page's own autoplay of its next song is stopped: Swift picks the next.
      if (api.stopDownload) {
        event.target.pause();
        return;
      }
      apply(event.target);
      report(event.target);
    }, true);
    doc.addEventListener('ratechange', (event) => {
      const media = event.target;
      if (adShowing() || media.playbackRate === target) {
        report(media);
        return;
      }
      resets += 1;
      if (resets > MAX_RESETS) {
        target = lower(target);
        resets = 0;
      }
      apply(media);
    }, true);
    doc.addEventListener('volumechange', (event) => {
      if (!event.target.muted) event.target.muted = true;
    }, true);
    // A pause the downloader did not ask for (a stall, the page's own) is undone.
    doc.addEventListener('pause', (event) => {
      const media = event.target;
      if (media.ended || api.stopDownload) return;
      win.setTimeout(() => {
        if (media.paused && !media.ended && !api.stopDownload) media.play().catch(() => {});
      }, 500);
    }, true);
    // ('ended', not true: a whole song still being fetched carries on.)
    doc.addEventListener('ended', () => {
      api.stopDownload = 'ended';
      api.event('downloadEnded');
    }, true);
  }

  return { RATES, GIVE_UP_MS, lower, bufferedWhole, install };
})();

if (typeof window !== 'undefined' && window.__musicApp && window.__musicAppConfig && window.__musicAppConfig.downloader) {
  MusicAppDownload.install(window, window.__musicApp);
}
