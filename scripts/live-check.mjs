// The scheduled live check (.github/workflows/live-check.yml): opens YouTube Music's mobile page in
// WebKit as an iPhone, signed out, with the app's page scripts and request blocklist, plays one
// song, seeks in it, and fails when no song starts, an ad plays or the seek does not land (the
// player's scrubber uses the same command). A sign-in or bot wall is reported as
// inconclusive (a warning), not a failure. Runs in CI only: `node scripts/live-check.mjs`.
import { readFileSync } from 'node:fs';
import { devices, webkit } from 'playwright';

const SONG = 'https://music.youtube.com/watch?v=dQw4w9WgXcQ';
const WAIT_MS = 120_000;
const PLAYED_SECONDS = 8;
const SEEK_TO = 60;

const root = new URL('../', import.meta.url);
const read = (path) => readFileSync(new URL(path, root), 'utf8');

// The same scripts, in the same order, as PlayerController.scriptFiles.
const controller = read('MusicApp/Player/PlayerController.swift');
const listed = controller.match(/static let scriptFiles = \[([^\]]*)\]/);
if (!listed) throw new Error('scriptFiles not found in PlayerController.swift');
const names = [...listed[1].matchAll(/"([a-z]+)"/g)].map((match) => match[1]);
const blocked = JSON.parse(read('Web/blocklist.json')).map((rule) => new RegExp(rule.trigger['url-filter']));

const shim = `(() => {
  const post = (message) => {
    try { window.__liveCheckPost(JSON.parse(JSON.stringify(message))); } catch (_) {}
  };
  const channel = { postMessage: post };
  try {
    Object.defineProperty(window, 'webkit', { value: { messageHandlers: { musicApp: channel } }, configurable: true });
  } catch (_) {
    try { Object.defineProperty(window.webkit.messageHandlers, 'musicApp', { value: channel }); } catch (_) {}
  }
  window.__musicAppConfig = { adRemoval: true, version: 'live-check' };
})();`;

const device = devices['iPhone 15'] ?? devices['iPhone 14'] ?? devices['iPhone 13'];
if (!device) throw new Error('no iPhone among Playwright devices');
const browser = await webkit.launch();
const context = await browser.newContext({ ...device, locale: 'en-US' });
const messages = [];
let blockedCount = 0;
await context.exposeBinding('__liveCheckPost', (_source, message) => { messages.push(message); });
await context.route('**/*', (route) => {
  if (blocked.some((rule) => rule.test(route.request().url()))) {
    blockedCount += 1;
    return route.abort();
  }
  return route.continue();
});
await context.addInitScript(shim);
for (const name of names) await context.addInitScript(read(`Web/${name}.js`));
await context.addInitScript('window.__musicApp && window.__musicApp.setBackground(false);');

const page = await context.newPage();
const states = () => messages.filter((message) => message.type === 'state');
const events = (name) => messages.filter((message) => message.type === 'event' && message.name === name);

let outcome = 'fail';
let reason = 'no song started';
try {
  await page.goto(SONG, { waitUntil: 'domcontentloaded', timeout: 60_000 });
  if (new URL(page.url()).hostname.startsWith('consent.')) {
    // The most private choice on a consent page.
    await page.getByRole('button', { name: /reject all/i }).first().click({ timeout: 10_000 });
    await page.waitForURL(/music\.youtube\.com/, { timeout: 30_000 });
  }
  const started = Date.now();
  let pressed = 0;
  while (Date.now() - started < WAIT_MS) {
    await page.waitForTimeout(3_000);
    const text = await page.evaluate(() => (document.body && document.body.innerText) || '').catch(() => '');
    if (/confirm you.re not a bot|unusual traffic|sign in to confirm/i.test(text)) {
      outcome = 'inconclusive';
      reason = 'YouTube asked to sign in or prove it is not a bot';
      break;
    }
    const ads = states().some((state) => state.adShowing) || events('adDetected').length > 0;
    if (ads) {
      reason = 'an ad played';
      break;
    }
    const playing = states().find((state) => state.playing && state.position >= PLAYED_SECONDS && state.title);
    if (playing) {
      outcome = 'pass';
      reason = `played "${playing.title}" to ${Math.round(playing.position)} s with no ad`;
      break;
    }
    const elapsed = Date.now() - started;
    if (elapsed > 10_000 * (pressed + 1) && pressed < 4 && !states().some((state) => state.playing)) {
      pressed += 1;
      // The app's own play command first, then a real tap on the page's play button.
      if (pressed % 2 === 1) {
        await page.evaluate(() => window.__musicApp && window.__musicApp.command('play')).catch(() => {});
      } else {
        await page.locator('#play-pause-button, .play-pause-button, [aria-label="Play"]').first()
          .click({ timeout: 5_000 }).catch(() => {});
      }
    }
  }
  if (outcome === 'pass') {
    // The app's seek command, as the scrubber sends it; the media element must move there.
    await page.evaluate((seconds) => window.__musicApp.command('seek', seconds), SEEK_TO);
    await page.waitForTimeout(4_000);
    const position = await page.evaluate(() => {
      const element = document.querySelector('video, audio');
      return element ? element.currentTime : -1;
    });
    if (position >= SEEK_TO - 2) {
      reason += `; a seek to ${SEEK_TO} s landed at ${Math.round(position)} s`;
    } else {
      outcome = 'fail';
      reason = `a seek to ${SEEK_TO} s did not land (the song is at ${Math.round(position)} s)`;
    }
  }
  if (messages.length === 0 && outcome === 'fail') reason += '; the page scripts sent nothing';
} catch (error) {
  reason = `the page did not load (${error.message.split('\n')[0]})`;
}

const removed = events('adDataRemoved').reduce((sum, event) => sum + ((event.detail && event.detail.count) || 0), 0);
console.log(`Scripts: ${names.join(', ')}`);
console.log(`Page: ${page.url()}`);
console.log(`Messages: ${messages.length} (${states().length} states); ad entries removed: ${removed}; requests blocked: ${blockedCount}`);
for (const message of messages.filter((entry) => entry.type === 'log' && /seek|data saver/i.test(entry.text))) {
  console.log(`Page log: ${message.text}`);
}
const last = states().at(-1);
if (last) console.log(`Last state: playing=${last.playing} position=${Math.round(last.position)} adShowing=${last.adShowing} title="${last.title}"`);
await browser.close();

if (outcome === 'pass') {
  console.log(`Passed: ${reason}`);
} else if (outcome === 'inconclusive') {
  console.log(`::warning::Live check inconclusive: ${reason}`);
} else {
  console.log(`::error::Live check failed: ${reason}`);
  process.exit(1);
}
