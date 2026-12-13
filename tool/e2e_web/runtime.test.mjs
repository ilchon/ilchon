import assert from 'node:assert/strict';
import { mkdtemp, readFile, rm, stat, writeFile } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import path from 'node:path';
import test from 'node:test';
import { launchOptions } from './launch.mjs';
import { launch } from './runtime.mjs';
import setup from './setup.ts';
import { chromium, expect } from '@playwright/test';
import { RelayWire } from './wire.mjs';

async function fixture() {
  const root = await mkdtemp(path.join(tmpdir(), 'ilchon-ui-contract-'));
  await writeFile(path.join(root, 'index.html'), '<title>일촌</title><p>Flutter fixture</p>');
  return launch({ build: false, webRoot: root, evidenceRoot: root });
}

async function publish(url, event) {
  const socket = new WebSocket(url);
  await new Promise((resolve, reject) => {
    socket.onopen = () => socket.send(JSON.stringify(['EVENT', event]));
    socket.onmessage = ({ data }) => {
      const reply = JSON.parse(data);
      if (reply[0] === 'OK') { socket.close(); resolve(reply); }
    };
    socket.onerror = reject;
  });
}

test('serves its own port, passes relay addresses to the build, and preserves evidence after cleanup', async () => {
  const run = await fixture();
  try {
    assert.equal((await fetch(run.baseURL)).status, 200);
    assert.match(await (await fetch(run.baseURL)).text(), /Flutter fixture/);
    assert.equal((await fetch(`${run.baseURL}/missing.js`)).status, 404);
    assert.equal((await fetch(`${run.baseURL}/%2e%2e%2fpackage.json`)).status, 403);
    assert.ok(run.buildArgs.includes('--dart-define=ILCHON_BUILD=test'));
    assert.ok(run.buildArgs.includes(`--dart-define=ILCHON_TEST_RELAYS=${run.relays.join(',')}`));
    await writeFile(path.join(run.evidenceDir, 'step.txt'), 'proof');
  } finally { await run.close(); }
  assert.equal(await readFile(path.join(run.evidenceDir, 'step.txt'), 'utf8'), 'proof');
  assert.equal(JSON.parse(await readFile(path.join(run.evidenceDir, 'session.json'))).cleanedUp, true);
  await assert.rejects(fetch(run.baseURL));
  for (const port of Object.values(run.ports)) {
    await assert.rejects(fetch(`http://127.0.0.1:${port}`));
  }
});

test('real mode serves a supplied deployment build and plans deployment args for the current session', async () => {
  const root = await mkdtemp(path.join(tmpdir(), 'ilchon-real-build-'));
  await writeFile(path.join(root, 'index.html'), '<title>일촌</title><p>deployment fixture</p>');
  const run = await launch({ ...launchOptions({ E2E_CORE: 'real', E2E_WEB_ROOT: root }), evidenceRoot: root });
  try {
    assert.match(await (await fetch(run.baseURL)).text(), /deployment fixture/);
    assert.equal(run.buildKind, 'deploy');
    assert.ok(run.buildArgs.every(arg => !arg.startsWith('--dart-define=ILCHON_BUILD=')));
    assert.ok(run.buildArgs.includes(`--dart-define=ILCHON_TEST_RELAYS=${run.relays.join(',')}`));
  } finally { await run.close(); }
});

test('real mode rejects G2 conformance artifacts before starting a release session', async () => {
  const root = await mkdtemp(path.join(tmpdir(), 'ilchon-mixed-build-'));
  const webRoot = path.join(root, 'build');
  try {
    await writeFile(path.join(root, '.mdk-conformance-build.json'), '{}');
    for (const option of ['webRoot', 'webRootV2', 'channelResetRoot']) {
      await assert.rejects(launch({ core: 'real', evidenceRoot: webRoot, [option]: root }), /G2 conformance build/);
    }
    await assert.rejects(stat(webRoot), { code: 'ENOENT' });
  } finally { await rm(root, { recursive: true, force: true }); }
});

test('attached sessions enforce the same release and G2 build distinction', async () => {
  const root = await mkdtemp(path.join(tmpdir(), 'ilchon-attached-build-'));
  const previous = { session: process.env.E2E_SESSION, conformance: process.env.E2E_MDK_CONFORMANCE };
  let run;
  try {
    await writeFile(path.join(root, 'index.html'), '<title>일촌</title>');
    await writeFile(path.join(root, '.mdk-conformance-build.json'), '{}');
    run = await launch({ build: false, webRoot: root, evidenceRoot: root, core: 'real', mdkConformance: true });
    process.env.E2E_SESSION = path.join(run.evidenceDir, 'session.json');
    delete process.env.E2E_MDK_CONFORMANCE;
    await assert.rejects(setup(), /G2 conformance build/);
    process.env.E2E_MDK_CONFORMANCE = '1';
    await setup();
  } finally {
    for (const [name, value] of [['E2E_SESSION', previous.session], ['E2E_MDK_CONFORMANCE', previous.conformance]]) {
      if (value === undefined) delete process.env[name];
      else process.env[name] = value;
    }
    await run?.close();
    await rm(root, { recursive: true, force: true });
  }
});

test('counts distinct accepted relay events and supports down/up without changing ports', async () => {
  const run = await fixture();
  const event = { id: 'a'.repeat(64), pubkey: 'b'.repeat(64), created_at: 1, kind: 1, tags: [], content: 'test', sig: '' };
  try {
    await publish(run.relays[0], event);
    await publish(run.relays[0], event);
    assert.equal((await run.relayStats()).R1.acceptedUniqueEvents, 1);
    await run.control('down', 'R1');
    await assert.rejects(fetch(`http://127.0.0.1:${run.ports.R1}`));
    assert.deepEqual((await run.relayStats()).R1, { available: false, acceptedUniqueEvents: null });
    await run.control('up', 'R1');
    assert.equal((await run.relayStats()).R1.acceptedUniqueEvents, 1);
    await run.control('delay 20');
    assert.equal((await run.relayStats()).R2.acceptedUniqueEvents, 0);
    await run.control('reset');
  } finally { await run.close(); }
});

test('switches only the requesting profile to version 2 at the same origin', async () => {
  const root = await mkdtemp(path.join(tmpdir(), 'ilchon-update-'));
  const v2 = await mkdtemp(path.join(tmpdir(), 'ilchon-update-v2-'));
  await writeFile(path.join(root, 'index.html'), '<title>일촌</title><p>version one</p>');
  await writeFile(path.join(v2, 'index.html'), '<title>일촌</title><p>version two</p>');
  await writeFile(path.join(root, 'flutter_service_worker.js'), '// worker one');
  await writeFile(path.join(v2, 'flutter_service_worker.js'), '// worker two');
  const run = await launch({ build: false, webRoot: root, webRootV2: v2, evidenceRoot: root });
  try {
    const selected = await fetch(`${run.baseURL}/__e2e/build`, { method: 'POST', body: JSON.stringify({ version: '2' }) });
    assert.equal(selected.status, 200);
    const cookie = selected.headers.get('set-cookie').split(';')[0];
    assert.match(await (await fetch(run.baseURL, { headers: { cookie } })).text(), /version two/);
    assert.match(await (await fetch(run.baseURL)).text(), /version one/);
    assert.equal(await (await fetch(`${run.baseURL}/flutter_service_worker.js`, { headers: { cookie } })).text(), '// worker two');
    assert.equal((await fetch(`${run.baseURL}/__e2e/build`, { method: 'POST', body: '{"version":"missing"}' })).status, 400);
  } finally { await run.close(); }
});

test('keeps each profile build on its own origin without cookies and closes both servers', async () => {
  const root = await mkdtemp(path.join(tmpdir(), 'ilchon-profile-build-'));
  const v2 = await mkdtemp(path.join(tmpdir(), 'ilchon-profile-build-v2-'));
  await writeFile(path.join(root, 'index.html'), 'version one');
  await writeFile(path.join(v2, 'index.html'), 'version two');
  await writeFile(path.join(root, 'sw.js'), '// worker one');
  await writeFile(path.join(v2, 'sw.js'), '// worker two');
  const run = await launch({ build: false, webRoot: root, webRootV2: v2, evidenceRoot: root, perProfileBuilds: true });
  const a = run.deviceAURL;
  const b = run.baseURL;
  const select = (url, version) => fetch(`${url}/__e2e/build`, { method: 'POST', body: JSON.stringify({ version }) });
  const content = async (url, file = '') => (await fetch(`${url}/${file}`)).text();
  try {
    assert.ok(a);
    assert.notEqual(a, b);
    assert.equal(await content(a), 'version one');
    assert.equal(await content(b), 'version one');
    assert.equal((await select(a, '2')).status, 200);
    assert.equal(await content(a), 'version two');
    assert.equal(await content(a, 'sw.js'), '// worker two');
    assert.equal(await content(b), 'version one');
    assert.equal(await content(b, 'sw.js'), '// worker one');
    assert.equal((await select(b, '2')).status, 200);
    assert.equal((await select(a, '1')).status, 200);
    assert.equal(await content(a, 'sw.js'), '// worker one');
    assert.equal(await content(b, 'sw.js'), '// worker two');
    assert.equal((await select(b, 'missing')).status, 400);
    assert.equal(await content(b, 'sw.js'), '// worker two');
    assert.equal((await select(b, '1')).status, 200);
    assert.equal(await content(b, 'sw.js'), '// worker one');
  } finally { await run.close(); }
  await assert.rejects(fetch(a));
  await assert.rejects(fetch(b));
});

test('exposes accepted event identifiers for measurement without plaintext or signatures', async () => {
  const run = await fixture();
  const event = { id: 'c'.repeat(64), pubkey: 'd'.repeat(64), created_at: 1, kind: 30078, tags: [], content: 'must stay private', sig: 'must stay private' };
  try {
    await publish(run.relays[0], event);
    await publish(run.relays[1], event);
    const response = await fetch(`${run.baseURL}/__e2e/events`);
    assert.equal(response.status, 200);
    const events = await response.json();
    assert.deepEqual(events.R1, { available: true, events: [{ id: event.id, kind: event.kind }] });
    assert.deepEqual(events.R2, events.R1);
    assert.deepEqual(events.R3, { available: true, events: [] });
    await run.control('down', 'R1');
    assert.deepEqual((await (await fetch(`${run.baseURL}/__e2e/events`)).json()).R1, { available: false, events: null });
  } finally { await run.close(); }
});

test('Chromium routing delivers reversed and duplicate relay EVENT frames and gates outgoing events', async () => {
  const run = await fixture();
  let browser;
  try {
    browser = await chromium.launch({ headless: true, executablePath: process.env.E2E_CHROME, args: ['--no-sandbox', '--disable-gpu'] });
    const context = await browser.newContext();
    const wire = await RelayWire.attach(context, run.relays);
    wire.mode = 'hold';
    const page = await context.newPage();
    await page.goto(run.baseURL);
    const unlisted = `${run.relays[0]}?not-in-session=1`;
    assert.equal(await page.evaluate(url => new Promise(resolve => {
      const socket = new WebSocket(url);
      socket.onopen = () => { socket.close(); resolve('open'); };
      socket.onclose = () => resolve('closed');
    }), unlisted), 'closed');
    await page.evaluate(async url => {
      window.received = [];
      window.relaySocket = new WebSocket(url);
      window.relaySocket.onmessage = event => window.received.push(JSON.parse(event.data));
      await new Promise(resolve => { window.relaySocket.onopen = resolve; });
      window.relaySocket.send('["REQ","browser",{}]');
    }, run.relays[0]);
    const first = { id: 'e'.repeat(64), pubkey: 'b'.repeat(64), created_at: 1, kind: 445, tags: [], content: 'fixture one', sig: '' };
    const second = { ...first, id: 'f'.repeat(64), content: 'fixture two' };
    await publish(run.relays[0], first);
    await publish(run.relays[0], second);
    await expect.poll(() => wire.held.filter(item => item.event).length).toBe(2);
    assert.deepEqual(wire.release(true), [second.id, first.id]);
    await expect.poll(() => page.evaluate(() => window.received.filter(frame => frame[0] === 'EVENT').map(frame => frame[2].id))).toEqual([second.id, first.id]);
    wire.mode = 'duplicate';
    wire.holdOutgoing = true;
    const third = { ...first, id: '1'.repeat(64), content: 'fixture three' };
    await page.evaluate(event => window.relaySocket.send(JSON.stringify(['EVENT', event])), third);
    await expect.poll(() => wire.outgoing.length).toBe(1);
    assert.equal((await run.relayStats()).R1.acceptedUniqueEvents, 2);
    wire.releaseOutgoing();
    await expect.poll(() => page.evaluate(id => window.received.filter(frame => frame[0] === 'EVENT' && frame[2].id === id).length, third.id)).toBe(2);
    assert.deepEqual(wire.replayed, [third.id]);
    assert.equal((await run.relayStats()).R1.acceptedUniqueEvents, 3);
  } finally { await browser?.close(); await run.close(); }
});

test('Chromium routes backup relay requests to the local session', async () => {
  const run = await fixture();
  let browser;
  try {
    browser = await chromium.launch({ headless: true, executablePath: process.env.E2E_CHROME, args: ['--no-sandbox', '--disable-gpu'] });
    const context = await browser.newContext();
    await RelayWire.attach(context, run.relays);
    const page = await context.newPage();
    await page.goto(run.baseURL);
    const result = await page.evaluate(() => new Promise(resolve => {
      const socket = new WebSocket('wss://relay.primal.net');
      socket.onopen = () => socket.send('["REQ","backup",{"kinds":[30078]}]');
      socket.onmessage = event => {
        resolve(JSON.parse(event.data));
        socket.close();
      };
      socket.onclose = () => resolve('closed');
    }));
    assert.deepEqual(result, ['EOSE', 'backup']);
  } finally { await browser?.close(); await run.close(); }
});
