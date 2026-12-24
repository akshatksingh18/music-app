// Shared by both phones: icons, drawn covers, made-up music and small pieces of markup.
const paths = {
  home: 'M4 11l8-7 8 7v9h-5v-6H9v6H4z', search: 'M10.5 4a6.5 6.5 0 100 13 6.5 6.5 0 000-13zM15.5 15.5L21 21', lib: 'M5 4v16M10 4v16M14 4l5 16', plus: 'M12 4v16M4 12h16',
  gear: 'M12 8.5a3.5 3.5 0 100 7 3.5 3.5 0 000-7zM12 2v3M12 19v3M2 12h3M19 12h3M5 5l2 2M17 17l2 2M19 5l-2 2M7 17l-2 2', dots: 'M5 12h.01M12 12h.01M19 12h.01', play: 'M7 4l13 8-13 8z', pause: 'M8 4v16M16 4v16',
  next: 'M5 5l11 7-11 7zM19 5v14', prev: 'M19 5L8 12l11 7zM5 5v14', shuffle: 'M3 7h4l10 10h4M3 17h4l3-3M14 10l3-3h4M18 4l3 3-3 3M18 14l3 3-3 3', repeat: 'M4 12V9a3 3 0 013-3h12M16 3l3 3-3 3M20 12v3a3 3 0 01-3 3H5M8 15l-3 3 3 3',
  back: 'M15 5l-7 7 7 7', down: 'M5 9l7 7 7-7', right: 'M9 5l7 7-7 7', check: 'M7 12.5l3.5 3.5L17 9', add: 'M12 3a9 9 0 100 18 9 9 0 000-18zM12 8v8M8 12h8', dl: 'M12 3a9 9 0 100 18 9 9 0 000-18zM12 7v9M8.5 12.5L12 16l3.5-3.5',
  share: 'M12 15V3M8 7l4-4 4 4M7 11H5v10h14V11h-2', queue: 'M4 6h16M4 12h16M4 18h16', timer: 'M12 6a7.5 7.5 0 100 15 7.5 7.5 0 000-15zM12 10v4M9 2h6', device: 'M3 5h9M3 5v12h6M14 9h7v12h-7zM17.5 15h.01',
  heart: 'M12 20S4 15 4 9a4 4 0 018-1 4 4 0 018 1c0 6-8 11-8 11z', sort: 'M8 5v14M5 8l3-3 3 3M16 19V5M13 16l3 3 3-3', grid: 'M4 4h6v6H4zM14 4h6v6h-6zM4 14h6v6H4zM14 14h6v6h-6z', pin: 'M9 3h6l-1 6 4 4H6l4-4zM12 13v8',
  radio: 'M12 12h.01M8 8a6 6 0 000 8M16 8a6 6 0 010 8M5 5a10 10 0 000 14M19 5a10 10 0 010 14', person: 'M12 4a4 4 0 100 8 4 4 0 000-8zM4 21c1-5 4-7 8-7s7 2 8 7', disc: 'M12 3a9 9 0 100 18 9 9 0 000-18zM12 11a1 1 0 100 2 1 1 0 000-2', x: 'M5 5l14 14M19 5L5 19',
  fill: 'M7 7l10 10M7 14V7h7', stats: 'M5 20v-7M12 20V5M19 20V9', clock: 'M12 3a9 9 0 100 18 9 9 0 000-18zM12 7v5l3 2', lock: 'M6 11h12v9H6zM8 11V8a4 4 0 018 0v3', cloud: 'M7 18a4 4 0 010-8 5 5 0 019-1 4 4 0 011 9z', bell: 'M6 17V11a6 6 0 0112 0v6l2 1H4zM10 21h4', info: 'M12 3a9 9 0 100 18 9 9 0 000-18zM12 11v6M12 7h.01',
  note: 'M9 18V5l10-2v13M9 18a3 3 0 11-3-3 3 3 0 013 3zM19 16a3 3 0 11-3-3 3 3 0 013 3z', pen: 'M4 20l1-5L16 4l4 4L9 19z', mark: 'M6 3h12v18l-6-5-6 5z', words: 'M4 5h16v11h-9l-4 4v-4H4z', pic: 'M4 5h16v14H4zM4 16l5-5 4 4 3-3 4 4', qr: 'M4 4h6v6H4zM14 4h6v6h-6zM4 14h6v6H4zM14 14h2M20 14v6M15 20h1', air: 'M12 15l6 6H6zM5 16a9 9 0 1114 0',
};
const solid = ['play', 'next', 'prev'];
const ic = (k, n = 24, w = 1.9) => `<svg class="i" width="${n}" height="${n}" viewBox="0 0 24 24" fill="${solid.includes(k) ? 'currentColor' : 'none'}" stroke="currentColor" stroke-width="${k === 'dots' ? 3.4 : k === 'pause' ? 4 : w}" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="${paths[k]}"/></svg>`;

// title, artist, length, cover colours (main, light, dark)
const songs = [['Blue Hour', 'Sora Vale', '3:42', '#2c7a8c', '#ffe8ac', '#0d3c4a'], ['Afterglow', 'Atlas June', '4:03', '#c2452f', '#ffd68f', '#5b1430'], ['Soft Landing', 'Mira Lane', '3:12', '#4d8a57', '#f4f2c0', '#143c2f'], ['Folded Light', 'Ada Day', '2:59', '#b0573f', '#fbe6d4', '#46243a'],
  ['Blue in Motion', 'The Intervals', '4:28', '#5a4ee0', '#e0f7b0', '#1c174f'], ['City Limits', 'Rio Ames', '3:18', '#d07a24', '#ffe3a8', '#3d2028'], ['Northbound', 'Sora Vale', '3:04', '#4d6b7d', '#e9c2b0', '#14293a'], ['First Train', 'Kellan Bay', '3:51', '#b23a58', '#fbe3d3', '#45142c'], ['Golden Gate', 'Arlo & June', '4:06', '#a5673a', '#ffe9d1', '#40201f'], ['Paper Sea', 'Loop Theory', '3:02', '#8a3f7c', '#f3cdea', '#35133a']];
const lists = [['Night drive', 0], ['Deep focus', 4], ['Slow mornings', 2], ['Friday edits', 5], ['Evening run', 7], ['Blue room', 6]];
const words = ['Streetlights on the water', 'We follow the line', 'The last train is leaving', 'We’re taking our time', 'Hold the window open', 'Let the morning in', 'Nobody has to hurry', 'Nobody has to win'];

function art(i, n = 48, cls = '') {
  const [, , , a, b, c] = songs[i % songs.length], k = i % 5;
  const shape = [`<circle cx="62" cy="40" r="24" fill="${b}"/><path d="M0 72q25-18 50 0t50 0v28H0z" fill="${c}"/>`, `<path d="M0 100L50 14l50 86z" fill="${c}"/><circle cx="50" cy="46" r="15" fill="${b}"/>`, `<path d="M14 100V44a36 36 0 0172 0v56z" fill="${c}"/><path d="M36 100V56a14 14 0 0128 0v44z" fill="${b}"/>`, `<rect x="16" y="16" width="44" height="68" fill="${c}"/><rect x="44" y="34" width="40" height="50" fill="${b}" opacity=".9"/>`, `<circle cx="50" cy="50" r="36" fill="${c}"/><circle cx="50" cy="50" r="22" fill="${a}"/><circle cx="50" cy="50" r="9" fill="${b}"/>`][k];
  return `<svg class="art ${cls}" width="${n}" height="${n}" viewBox="0 0 100 100" aria-hidden="true"><rect width="100" height="100" fill="${a}"/>${shape}</svg>`;
}
const face = (i, n) => { const [, , , a, b, c] = songs[i % songs.length]; return `<svg class="art round" width="${n}" height="${n}" viewBox="0 0 100 100" aria-hidden="true"><rect width="100" height="100" fill="${a}"/><circle cx="50" cy="41" r="19" fill="${b}"/><path d="M12 100q4-36 38-36t38 36z" fill="${c}"/></svg>`; };

const S = { page: 'home', sheet: '', song: 0, playing: false, saved: new Set([0, 2, 4, 6]), accent: 'teal', cover: 'colour', corner: 'picture', libChip: -1, homeChip: 0 };
const b = (act, html, cls = '', label = '') => `<button data-a="${act}" class="${cls}"${label ? ` aria-label="${label}"` : ''}>${html}</button>`;
const hit = (act, icon, label, n = 24, cls = '') => b(act, ic(icon, n), 'hit ' + cls, label);
const txt = (t, s = '') => `<span class="txt"><b>${t}</b>${s ? `<small>${s}</small>` : ''}</span>`;
const strip = html => `<div class="strip">${html}</div>`;
const tick = (i, n = 24) => S.saved.has(i) ? `<svg class="i on-c" width="${n}" height="${n}" viewBox="0 0 24 24" aria-hidden="true"><circle cx="12" cy="12" r="10" fill="currentColor"/><path d="${paths.check}" stroke="#121212" stroke-width="2.4" fill="none"/></svg>` : ic('add', n);
const line = '<div class="line"><i></i></div>';
const playIcon = n => ic(S.playing ? 'pause' : 'play', n);
const range = (from, to) => Array.from({ length: to - from }, (_, k) => from + k);
