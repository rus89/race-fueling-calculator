#!/usr/bin/env node
// Check a local release through Chrome's real UI, without npm dependencies.
import { spawn } from 'node:child_process';
import { access, mkdtemp, readFile, rm } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { setTimeout as delay } from 'node:timers/promises';

const timeoutMs = 30_000;
let chrome;
let profile;
let cdp;
let chromeLog = '';
let chromeClosed;
let cleanupPromise;
const failures = [];

function check(condition, message) {
  if (!condition) throw new Error(message);
}

async function waitFor(description, action, timeout = timeoutMs) {
  const deadline = Date.now() + timeout;
  while (Date.now() < deadline) {
    check(!failures.length, failures.join('\n'));
    if (chrome?.exitCode != null) {
      throw new Error(`Chrome exited (${chrome.exitCode}). ${chromeLog.slice(-2000)}`);
    }
    const result = await action();
    if (result) return result;
    await delay(100);
  }
  throw new Error(`Timed out after ${timeout / 1000}s: ${description}${description === 'Chrome debugging endpoint' ? `. Check Chrome launch permissions. ${chromeLog.slice(-1500)}` : ''}`);
}

async function findChrome() {
  const candidates = process.env.CHROME_EXECUTABLE
    ? [process.env.CHROME_EXECUTABLE]
    : process.platform === 'darwin'
      ? ['/Applications/Google Chrome.app/Contents/MacOS/Google Chrome',
        join(process.env.HOME ?? '', 'Applications/Google Chrome.app/Contents/MacOS/Google Chrome')]
      : process.platform === 'win32'
        ? [join(process.env.PROGRAMFILES ?? '', 'Google/Chrome/Application/chrome.exe'),
          join(process.env.LOCALAPPDATA ?? '', 'Google/Chrome/Application/chrome.exe')]
        : ['/usr/bin/google-chrome', '/usr/bin/google-chrome-stable', '/usr/bin/chromium', '/usr/bin/chromium-browser'];
  for (const path of candidates) {
    try { await access(path); return path; } catch { /* Try the next installed location. */ }
  }
  throw new Error('Chrome was not found. Set CHROME_EXECUTABLE to the Chrome executable path.');
}

class DevTools {
  constructor(socket) {
    this.socket = socket;
    this.nextId = 0;
    this.pending = new Map();
    this.listeners = new Map();
    socket.addEventListener('message', ({ data }) => {
      const message = JSON.parse(data);
      if (message.id) {
        const pending = this.pending.get(message.id);
        if (!pending) return;
        this.pending.delete(message.id);
        clearTimeout(pending.timer);
        if (message.error) pending.reject(new Error(`${pending.method}: ${message.error.message}`));
        else pending.resolve(message.result);
      } else {
        for (const listener of this.listeners.get(message.method) ?? []) listener(message.params);
      }
    });
    socket.addEventListener('close', () => {
      for (const pending of this.pending.values()) {
        clearTimeout(pending.timer);
        pending.reject(new Error(`Chrome connection closed during ${pending.method}`));
      }
      this.pending.clear();
    });
  }
  on(method, listener) {
    const listeners = this.listeners.get(method) ?? [];
    listeners.push(listener);
    this.listeners.set(method, listeners);
  }
  send(method, params = {}) {
    return new Promise((resolve, reject) => {
      const id = ++this.nextId;
      const timer = setTimeout(() => {
        this.pending.delete(id);
        reject(new Error(`Chrome did not respond to ${method} within 10s`));
      }, 10_000);
      this.pending.set(id, { resolve, reject, timer, method });
      this.socket.send(JSON.stringify({ id, method, params }));
    });
  }
  async evaluate(expression) {
    const result = await this.send('Runtime.evaluate', { expression, returnByValue: true, awaitPromise: true });
    check(!result.exceptionDetails, `Browser evaluation failed: ${result.exceptionDetails?.text}`);
    return result.result.value;
  }
  async names() {
    const { nodes } = await this.send('Accessibility.getFullAXTree');
    return [...new Set(nodes.filter(node => !node.ignored).map(node => node.name?.value).filter(Boolean))];
  }
}

const pf = 'Precision Fuel PF 30 Gel';
const caf = 'Maurten Gel 100 CAF 100';
const sis = 'SiS Beta Fuel Drink';
const expectedActions = {
  80: [['00:30', pf, '½'], ['01:00', caf, '½'], ['01:30', pf, '½'],
    ['02:00', caf, '½'], ['02:30', pf, '½'], ['03:00', caf, '½'],
    ['03:30', pf, '½'], ['04:00', caf, '½'], ['04:30', 'Clif Bloks', '1']],
  60: [['00:45', pf, '½'], ['01:30', 'Clif Bloks', '1'], ['02:30', pf, '½'],
    ['03:30', caf, '1'], ['04:30', pf, '½']],
};

async function verifyPlan(target, total, raceName) {
  const names = await waitFor(`${target} g/hr UI with ${total} g total carbs`, async () => {
    const labels = await cdp.names();
    return labels.some(label => label.startsWith(`Total carbs: ${total} g`)) &&
      labels.some(label => label.includes(`Target intake — ${target} g/hr`)) && labels;
  });
  check(names.includes(raceName), `${target} g/hr: missing fixture race heading ${raceName}`);
  const actions = names.filter(label => /^\d\d:\d\d\. Take /.test(label));
  check(actions.length === expectedActions[target].length,
    `${target} g/hr: expected ${expectedActions[target].length} solid actions; found ${actions.length}: ${actions.join(' | ')}`);
  for (const [index, [time, product, portion]] of expectedActions[target].entries()) {
    const prefix = `${time}. Take ${portion} × ${product}.`;
    check(actions[index]?.startsWith(prefix), `${target} g/hr action ${index + 1}: expected ${prefix}; found ${actions[index]}`);
  }
  const bottles = names.filter(label => /\. Bottle \d+\. /.test(label));
  check(bottles.length === 5, `${target} g/hr: expected five drink windows; found ${bottles.length}: ${bottles.join(' | ')}`);
  const windows = ['00:00–01:00', '01:00–02:00', '02:00–03:00', '03:00–04:00', '04:00–04:30'];
  for (const [index, window] of windows.entries()) {
    const product = index < 4 ? sis : 'Maurten Drink Mix 160';
    check(bottles[index]?.startsWith(`${product}. Bottle ${index < 4 ? index + 1 : 1}. ${window}.`),
      `${target} g/hr: missing ${product} window ${window}; found ${bottles[index]}`);
  }
  for (const [index, time] of ['01:30', '03:00'].entries()) {
    const pickup = `Aid ${index + 1} · ${time} · Refill ${sis}`;
    check(names.includes(pickup), `${target} g/hr: missing pickup ${pickup}`);
  }
  console.log(`PASS ${target} g/hr: ${total} g shown, ${actions.length} timed solid actions, five drink windows, SiS pickups at 01:30 and 03:00.`);
}

async function main() {
  check(process.argv.length === 3, 'Usage: node scripts/smoke-web.mjs <preview-url>');
  let url;
  try { url = new URL(process.argv[2]); } catch { throw new Error('Preview URL must be a valid loopback HTTP URL.'); }
  check(url.protocol === 'http:' && ['127.0.0.1', 'localhost', '[::1]'].includes(url.hostname),
    'Preview URL must use HTTP on localhost, 127.0.0.1, or [::1].');
  check(!url.username && !url.password, 'Preview URL must not include credentials.');
  const fixture = JSON.parse(await readFile(new URL('./fixtures/andalucia-stage-3.json', import.meta.url), 'utf8'));
  const executable = await findChrome();
  profile = await mkdtemp(join(tmpdir(), 'bonk-smoke-'));
  chrome = spawn(executable, ['--headless=new', `--user-data-dir=${profile}`,
    '--remote-debugging-address=127.0.0.1', '--remote-debugging-port=0',
    '--no-first-run', '--no-default-browser-check', '--disable-background-networking',
    '--disable-component-update', '--disable-sync', 'about:blank'], { stdio: ['ignore', 'ignore', 'pipe'] });
  chromeClosed = new Promise(resolve => chrome.once('close', resolve));
  chrome.on('error', error => failures.push(`Could not start Chrome: ${error.message}`));
  chrome.stderr.on('data', chunk => { chromeLog = (chromeLog + chunk).slice(-8000); });
  const port = await waitFor('Chrome debugging endpoint', async () => {
    try { return Number((await readFile(join(profile, 'DevToolsActivePort'), 'utf8')).split('\n')[0]); }
    catch (error) { if (error.code !== 'ENOENT') throw error; return false; }
  });
  const response = await fetch(`http://127.0.0.1:${port}/json/list`, { signal: AbortSignal.timeout(5000) });
  check(response.ok, `Chrome target discovery returned HTTP ${response.status}`);
  const target = (await response.json()).find(item => item.type === 'page');
  check(target?.webSocketDebuggerUrl, 'Chrome did not expose an initial page target.');
  const socket = new WebSocket(target.webSocketDebuggerUrl);
  await new Promise((resolve, reject) => {
    const timer = setTimeout(() => reject(new Error('Chrome WebSocket connection timed out')), 5000);
    socket.addEventListener('open', () => { clearTimeout(timer); resolve(); }, { once: true });
    socket.addEventListener('error', () => { clearTimeout(timer); reject(new Error('Chrome WebSocket connection failed')); }, { once: true });
  });
  cdp = new DevTools(socket);
  const pendingLocal = new Map();
  let lastNetworkActivity = Date.now();
  const local = value => { try { return new URL(value).origin === url.origin; } catch { return false; } };
  cdp.on('Runtime.exceptionThrown', ({ exceptionDetails: error }) => {
    failures.push(`Uncaught browser error: ${error.exception?.description ?? error.text}`);
  });
  cdp.on('Network.requestWillBeSent', ({ requestId, request }) => {
    if (local(request.url)) {
      pendingLocal.set(requestId, request.url);
      lastNetworkActivity = Date.now();
    } else if (pendingLocal.delete(requestId)) {
      lastNetworkActivity = Date.now();
    }
  });
  cdp.on('Network.loadingFinished', ({ requestId }) => {
    if (pendingLocal.delete(requestId)) lastNetworkActivity = Date.now();
  });
  cdp.on('Network.responseReceived', ({ response: result }) => {
    if (local(result.url) && result.status >= 400) failures.push(`Preview HTTP ${result.status}: ${result.url}`);
  });
  cdp.on('Network.loadingFailed', ({ requestId, errorText }) => {
    const requestUrl = pendingLocal.get(requestId);
    if (requestUrl) {
      failures.push(`Preview request failed: ${requestUrl}: ${errorText}`);
      pendingLocal.delete(requestId);
      lastNetworkActivity = Date.now();
    }
  });
  await cdp.send('Runtime.enable');
  await cdp.send('Network.enable');
  await cdp.send('Page.enable');
  await cdp.send('Accessibility.enable');
  // A fresh profile protects real plans. The legacy shared_preferences web codec
  // wraps a setString value in JSON again, so the storage payload is double encoded.
  await cdp.send('Page.addScriptToEvaluateOnNewDocument', {
    source: `if (location.origin === ${JSON.stringify(url.origin)}) localStorage.setItem('flutter.bonk_v1.working_plan', ${JSON.stringify(JSON.stringify(JSON.stringify(fixture)))});`,
  });
  await cdp.send('Emulation.setDeviceMetricsOverride', { width: 1800, height: 4000, deviceScaleFactor: 1, mobile: false });
  const navigation = await cdp.send('Page.navigate', { url: url.href });
  check(!navigation.errorText, `Could not open preview: ${navigation.errorText}`);
  await waitFor('Flutter accessibility activation', () => cdp.evaluate(`(() => {
    const placeholder = document.querySelector('flt-semantics-placeholder');
    if (!placeholder) return false;
    placeholder.click(); return true;
  })()`));
  await verifyPlan(80, 362, fixture.raceConfig.name);
  const readStoredPlan = () => cdp.evaluate(`JSON.parse(JSON.parse(localStorage.getItem('flutter.bonk_v1.working_plan')))`);
  const initialStored = await readStoredPlan();
  check(initialStored.isSeedFallback === false && initialStored.raceConfig.targetCarbsGPerHr === 80,
    'The explicit working-plan fixture did not load; check its storage schema and key.');
  // Focus the actual Flutter semantics slider; dispatch physical keyboard events
  // through Chrome so Flutter, rather than injected state, handles the change.
  await waitFor('target slider semantics', () => cdp.evaluate(`(() => {
    const target = document.querySelector('[aria-label="Target intake — 80 g/hr"] [role="slider"]');
    if (!target) return false;
    target.focus(); return document.activeElement === target;
  })()`));
  const arrowLeft = { key: 'ArrowLeft', code: 'ArrowLeft', windowsVirtualKeyCode: 37, nativeVirtualKeyCode: 37 };
  for (const target of [75, 70, 65, 60]) {
    await cdp.send('Input.dispatchKeyEvent', { type: 'keyDown', ...arrowLeft });
    await cdp.send('Input.dispatchKeyEvent', { type: 'keyUp', ...arrowLeft });
    await waitFor(`target slider at ${target} g/hr`, () => cdp.evaluate(
      `document.querySelector('[aria-label="Target intake — ${target} g/hr"] [role="slider"]') !== null`,
    ));
  }
  await verifyPlan(60, 270, fixture.raceConfig.name);
  await waitFor('the 60 g/hr edit to be saved', async () => {
    const saved = await readStoredPlan();
    return saved.isSeedFallback === false && saved.raceConfig.targetCarbsGPerHr === 60;
  });
  lastNetworkActivity = Date.now();
  try {
    await waitFor('preview requests to finish and remain idle for 1s', () =>
      pendingLocal.size === 0 && Date.now() - lastNetworkActivity >= 1000);
  } catch (error) {
    throw new Error(`${error.message}${pendingLocal.size ? `; pending: ${[...pendingLocal.values()].join(', ')}` : ''}`);
  }
  check(!failures.length, failures.join('\n'));
  console.log('PASS no uncaught browser errors or failed preview requests. Preview left running.');
}

function cleanup() {
  cleanupPromise ??= (async () => {
    cdp?.socket.close();
    if (chrome && chrome.exitCode === null && chrome.signalCode === null) {
      chrome.kill('SIGTERM');
      await Promise.race([chromeClosed, delay(3000)]);
      if (chrome.exitCode === null && chrome.signalCode === null) {
        chrome.kill('SIGKILL');
        await Promise.race([chromeClosed, delay(3000)]);
      }
    }
    if (profile) await rm(profile, { recursive: true, force: true, maxRetries: 3, retryDelay: 200 });
  })();
  return cleanupPromise;
}
for (const signal of ['SIGINT', 'SIGTERM']) {
  process.once(signal, () => { cleanup().finally(() => process.exit(signal === 'SIGINT' ? 130 : 143)); });
}
try {
  await main();
} catch (error) {
  console.error(`FAIL web smoke: ${error.message}`);
  process.exitCode = 1;
} finally {
  await cleanup();
}
