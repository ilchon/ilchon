import { spawn } from 'node:child_process';
import crypto from 'node:crypto';
import net from 'node:net';
import { fileURLToPath } from 'node:url';

const SERVER_PATH = fileURLToPath(new URL('./server.mjs', import.meta.url));
const CASE_TIMEOUT_MS = 10_000;

function randHex(bytes = 32) {
  return crypto.randomBytes(bytes).toString('hex');
}

function makeEvent({ kind, pubkey = randHex(32), created_at = Math.floor(Date.now() / 1000), tags = [], content = '' }) {
  return {
    id: randHex(32),
    pubkey,
    created_at,
    kind,
    tags,
    content,
    sig: randHex(64),
  };
}

function sleep(ms) {
  return new Promise((resolve) => setTimeout(resolve, ms));
}

function assert(cond, msg) {
  if (!cond) throw new Error(msg);
}

function startServerProcess() {
  return new Promise((resolve, reject) => {
    const child = spawn(process.execPath, [SERVER_PATH], {
      stdio: ['ignore', 'pipe', 'pipe'],
    });

    let stdoutBuf = '';
    let stderrBuf = '';
    let settled = false;

    const timer = setTimeout(() => {
      if (!settled) {
        settled = true;
        child.kill('SIGTERM');
        reject(new Error(`server startup timed out; stderr=${stderrBuf}`));
      }
    }, 5000);

    child.stderr.on('data', (chunk) => {
      stderrBuf += chunk.toString('utf8');
    });

    child.stdout.on('data', (chunk) => {
      if (settled) return;
      stdoutBuf += chunk.toString('utf8');
      const nl = stdoutBuf.indexOf('\n');
      if (nl !== -1) {
        const line = stdoutBuf.slice(0, nl).trim();
        settled = true;
        clearTimeout(timer);
        try {
          const ports = JSON.parse(line);
          resolve({ child, ports });
        } catch (err) {
          child.kill('SIGTERM');
          reject(new Error(`invalid server startup JSON: ${line} (${err.message})`));
        }
      }
    });

    child.on('exit', (code, signal) => {
      if (!settled) {
        settled = true;
        clearTimeout(timer);
        reject(new Error(`server exited early (code=${code}, signal=${signal}): ${stderrBuf}`));
      }
    });
  });
}

async function stopServerProcess(child) {
  if (!child || child.exitCode !== null || child.signalCode !== null) return;
  const exited = new Promise((resolve) => {
    child.once('exit', () => resolve());
  });
  child.kill('SIGTERM');
  await Promise.race([exited, sleep(3000)]);
  if (child.exitCode === null && child.signalCode === null) {
    child.kill('SIGKILL');
    await exited;
  }
}

async function sendCtl(ctlPort, relay, cmd) {
  const res = await fetch(`http://127.0.0.1:${ctlPort}/ctl`, {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ relay, cmd }),
  });
  const data = await res.json();
  if (!res.ok || !data.ok) {
    throw new Error(`ctl ${relay} "${cmd}" failed (${res.status}): ${JSON.stringify(data)}`);
  }
}

class WsHelper {
  constructor(ws) {
    this.ws = ws;
    this.messages = [];
    this.waiters = [];
    this.closed = false;
    this.closeInfo = null;
    this.closeWaiters = [];

    ws.addEventListener('message', (evt) => {
      const parsed = JSON.parse(String(evt.data));
      if (this.waiters.length > 0) {
        const w = this.waiters.shift();
        w.resolve(parsed);
      } else {
        this.messages.push(parsed);
      }
    });

    ws.addEventListener('close', (evt) => {
      this.closed = true;
      this.closeInfo = { code: evt.code, reason: evt.reason };
      while (this.waiters.length > 0) {
        const w = this.waiters.shift();
        w.reject(new Error(`ws closed (code=${evt.code}) while waiting for message`));
      }
      while (this.closeWaiters.length > 0) {
        const cw = this.closeWaiters.shift();
        cw.resolve(this.closeInfo);
      }
    });
  }

  send(arr) {
    this.ws.send(JSON.stringify(arr));
  }

  nextMessage(timeoutMs = 3000) {
    if (this.messages.length > 0) {
      return Promise.resolve(this.messages.shift());
    }
    if (this.closed) {
      return Promise.reject(new Error('ws already closed'));
    }
    return new Promise((resolve, reject) => {
      const waiter = {
        resolve: (val) => {
          clearTimeout(timer);
          resolve(val);
        },
        reject: (err) => {
          clearTimeout(timer);
          reject(err);
        },
      };
      const timer = setTimeout(() => {
        const idx = this.waiters.indexOf(waiter);
        if (idx !== -1) this.waiters.splice(idx, 1);
        reject(new Error(`timed out waiting for ws message (${timeoutMs}ms)`));
      }, timeoutMs);
      this.waiters.push(waiter);
    });
  }

  async expectNoMessage(durationMs) {
    if (this.messages.length > 0) {
      throw new Error(`expected no message, got ${JSON.stringify(this.messages[0])}`);
    }
    await new Promise((resolve, reject) => {
      const waiter = {
        resolve: (val) => {
          clearTimeout(timer);
          reject(new Error(`expected no message for ${durationMs}ms, got ${JSON.stringify(val)}`));
        },
        reject: () => {
          // Closed before timeout without receiving a message
          clearTimeout(timer);
          resolve();
        },
      };
      const timer = setTimeout(() => {
        const idx = this.waiters.indexOf(waiter);
        if (idx !== -1) this.waiters.splice(idx, 1);
        resolve();
      }, durationMs);
      this.waiters.push(waiter);
    });
  }

  waitClose(timeoutMs = 3000) {
    if (this.closed) return Promise.resolve(this.closeInfo);
    return new Promise((resolve, reject) => {
      const cw = {
        resolve: (info) => {
          clearTimeout(timer);
          resolve(info);
        },
      };
      const timer = setTimeout(() => {
        const idx = this.closeWaiters.indexOf(cw);
        if (idx !== -1) this.closeWaiters.splice(idx, 1);
        reject(new Error(`timed out waiting for ws close (${timeoutMs}ms)`));
      }, timeoutMs);
      this.closeWaiters.push(cw);
    });
  }

  close() {
    try {
      if (this.ws.readyState === WebSocket.OPEN || this.ws.readyState === WebSocket.CONNECTING) {
        this.ws.close();
      }
    } catch {
      // ignore
    }
  }
}

function openWs(port, cleanupList, timeoutMs = 3000) {
  return new Promise((resolve, reject) => {
    const ws = new WebSocket(`ws://127.0.0.1:${port}`);
    const helper = new WsHelper(ws);
    cleanupList.push(() => helper.close());

    const timer = setTimeout(() => {
      helper.close();
      reject(new Error(`ws open timed out on port ${port}`));
    }, timeoutMs);

    ws.addEventListener(
      'open',
      () => {
        clearTimeout(timer);
        resolve(helper);
      },
      { once: true },
    );

    ws.addEventListener(
      'error',
      () => {
        clearTimeout(timer);
        reject(new Error(`ws connection error on port ${port}`));
      },
      { once: true },
    );
  });
}

function expectTcpRefused(port, cleanupList, timeoutMs = 3000) {
  return new Promise((resolve, reject) => {
    const sock = net.createConnection({ host: '127.0.0.1', port });
    cleanupList.push(() => {
      if (!sock.destroyed) sock.destroy();
    });

    const timer = setTimeout(() => {
      sock.destroy();
      reject(new Error(`TCP connect to ${port} timed out (expected ECONNREFUSED)`));
    }, timeoutMs);

    sock.once('connect', () => {
      clearTimeout(timer);
      sock.destroy();
      reject(new Error(`TCP connect to ${port} succeeded (expected ECONNREFUSED)`));
    });

    sock.once('error', (err) => {
      clearTimeout(timer);
      if (err.code === 'ECONNREFUSED') {
        resolve();
      } else {
        reject(new Error(`expected ECONNREFUSED on port ${port}, got ${err.code || err.message}`));
      }
    });
  });
}

async function collectUntilEose(ws, subId) {
  const events = [];
  while (true) {
    const msg = await ws.nextMessage(3000);
    if (msg[0] === 'EVENT' && msg[1] === subId) {
      events.push(msg[2]);
    } else if (msg[0] === 'EOSE' && msg[1] === subId) {
      return events;
    } else {
      throw new Error(`unexpected message while collecting REQ ${subId}: ${JSON.stringify(msg)}`);
    }
  }
}

async function publishAndAssertOk(ws, ev) {
  ws.send(['EVENT', ev]);
  const msg = await ws.nextMessage(3000);
  assert(
    Array.isArray(msg) && msg[0] === 'OK' && msg[1] === ev.id && msg[2] === true && msg[3] === '',
    `expected ["OK",${ev.id},true,""], got ${JSON.stringify(msg)}`,
  );
}

function buildCases(ports) {
  const ctl = (relay, cmd) => sendCtl(ports.ctl, relay, cmd);

  return [
    // --- RF-01 ~ RF-14 ---
    {
      id: 'RF-01',
      async run(cleanup) {
        await ctl('R1', 'down');
        await expectTcpRefused(ports.R1, cleanup);
        await ctl('R1', 'up');
        const ws = await openWs(ports.R1, cleanup);
        const ev = makeEvent({ kind: 30001 });
        await publishAndAssertOk(ws, ev);
      },
    },
    {
      id: 'RF-02',
      async run(cleanup) {
        await ctl('R2', 'down');
        await expectTcpRefused(ports.R2, cleanup);
        await ctl('R2', 'up');
        const ws = await openWs(ports.R2, cleanup);
        const ev = makeEvent({ kind: 30002 });
        await publishAndAssertOk(ws, ev);
      },
    },
    {
      id: 'RF-03',
      async run(cleanup) {
        await ctl('R1', 'silent');
        const ws = await openWs(ports.R1, cleanup);
        const ev = makeEvent({ kind: 30003 });
        ws.send(['EVENT', ev]);
        await ws.expectNoMessage(2000);
      },
    },
    {
      id: 'RF-04',
      async run(cleanup) {
        await ctl('R1', 'blackhole');
        await new Promise((resolve, reject) => {
          const sock = net.createConnection({ host: '127.0.0.1', port: ports.R1 });
          cleanup.push(() => {
            if (!sock.destroyed) sock.destroy();
          });
          let receivedBytes = 0;
          let timer = null;

          sock.on('connect', () => {
            const key = crypto.randomBytes(16).toString('base64');
            sock.write(
              [
                'GET / HTTP/1.1',
                `Host: 127.0.0.1:${ports.R1}`,
                'Upgrade: websocket',
                'Connection: Upgrade',
                `Sec-WebSocket-Key: ${key}`,
                'Sec-WebSocket-Version: 13',
                '',
                '',
              ].join('\r\n'),
            );
            timer = setTimeout(() => {
              sock.destroy();
              if (receivedBytes === 0) {
                resolve();
              } else {
                reject(new Error(`expected 0 bytes, received ${receivedBytes}`));
              }
            }, 2000);
          });

          sock.on('data', (chunk) => {
            receivedBytes += chunk.length;
            if (timer) clearTimeout(timer);
            sock.destroy();
            reject(new Error(`expected 0 response bytes in blackhole mode, got ${chunk.length} bytes`));
          });

          sock.on('end', () => {
            if (timer) clearTimeout(timer);
            reject(new Error('server closed socket prematurely in blackhole mode'));
          });

          sock.on('error', (err) => {
            if (timer) clearTimeout(timer);
            reject(new Error(`TCP error in blackhole mode: ${err.message}`));
          });
        });
      },
    },
    {
      id: 'RF-05',
      async run(cleanup) {
        await ctl('R1', 'delay 1500');
        const ws = await openWs(ports.R1, cleanup);
        const ev = makeEvent({ kind: 30005 });
        const t0 = performance.now();
        ws.send(['EVENT', ev]);
        const msg = await ws.nextMessage(5000);
        const elapsed = performance.now() - t0;
        assert(
          msg[0] === 'OK' && msg[1] === ev.id && msg[2] === true,
          `expected OK true for ${ev.id}, got ${JSON.stringify(msg)}`,
        );
        assert(elapsed >= 1500, `expected delay >= 1500ms, got ${elapsed.toFixed(1)}ms`);
      },
    },
    {
      id: 'RF-06',
      async run(cleanup) {
        await ctl('R1', 'reject blocked');
        const ws = await openWs(ports.R1, cleanup);
        const ev = makeEvent({ kind: 30006 });
        ws.send(['EVENT', ev]);
        const msg = await ws.nextMessage(3000);
        assert(
          msg[0] === 'OK' && msg[1] === ev.id && msg[2] === false && msg[3] === 'blocked: test',
          `expected ["OK",id,false,"blocked: test"], got ${JSON.stringify(msg)}`,
        );
      },
    },
    {
      id: 'RF-07',
      async run(cleanup) {
        await ctl('R1', 'ratelimit 2000');
        const ws = await openWs(ports.R1, cleanup);
        const ev = makeEvent({ kind: 30007 });
        ws.send(['EVENT', ev]);
        const msg = await ws.nextMessage(3000);
        assert(
          msg[0] === 'OK' && msg[1] === ev.id && msg[2] === false && msg[3] === 'rate-limited: 2000',
          `expected ["OK",id,false,"rate-limited: 2000"], got ${JSON.stringify(msg)}`,
        );
      },
    },
    {
      id: 'RF-08',
      async run(cleanup) {
        await ctl('R1', 'auth');
        const ws = await openWs(ports.R1, cleanup);
        const ev = makeEvent({ kind: 30008 });
        ws.send(['EVENT', ev]);
        const msg = await ws.nextMessage(3000);
        assert(
          msg[0] === 'OK' && msg[1] === ev.id && msg[2] === false && msg[3] === 'auth-required: test',
          `expected ["OK",id,false,"auth-required: test"], got ${JSON.stringify(msg)}`,
        );
      },
    },
    {
      id: 'RF-09',
      async run(cleanup) {
        await ctl('R1', 'duplicate');
        const ws = await openWs(ports.R1, cleanup);
        const ev = makeEvent({ kind: 30009 });
        ws.send(['EVENT', ev]);
        const msg = await ws.nextMessage(3000);
        assert(
          msg[0] === 'OK' && msg[1] === ev.id && msg[2] === true && msg[3] === 'duplicate: test',
          `expected ["OK",id,true,"duplicate: test"], got ${JSON.stringify(msg)}`,
        );
      },
    },
    {
      id: 'RF-10',
      async run(cleanup) {
        await ctl('R1', 'no-ok');
        const ws1 = await openWs(ports.R1, cleanup);
        const ev = makeEvent({ kind: 30010 });
        ws1.send(['EVENT', ev]);
        await ws1.expectNoMessage(2000);

        const ws2 = await openWs(ports.R1, cleanup);
        ws2.send(['REQ', 'rf10', { ids: [ev.id] }]);
        const events = await collectUntilEose(ws2, 'rf10');
        assert(events.length === 1 && events[0].id === ev.id, `expected stored event ${ev.id}, got ${events.length}`);
      },
    },
    {
      id: 'RF-11',
      async run(cleanup) {
        const ws1 = await openWs(ports.R1, cleanup);
        const ev = makeEvent({ kind: 30011 });
        await publishAndAssertOk(ws1, ev);

        await ctl('R1', 'wipe');

        const ws2 = await openWs(ports.R1, cleanup);
        ws2.send(['REQ', 'rf11', { ids: [ev.id] }]);
        const events = await collectUntilEose(ws2, 'rf11');
        assert(events.length === 0, `expected 0 events after wipe, got ${events.length}`);
      },
    },
    {
      id: 'RF-12',
      async run(cleanup) {
        await ctl('all', 'down');
        await expectTcpRefused(ports.R1, cleanup);
        await expectTcpRefused(ports.R2, cleanup);
        await expectTcpRefused(ports.R3, cleanup);

        await ctl('all', 'up');
        for (const [idx, port] of [ports.R1, ports.R2, ports.R3].entries()) {
          const ws = await openWs(port, cleanup);
          const ev = makeEvent({ kind: 30012 + idx });
          await publishAndAssertOk(ws, ev);
        }
      },
    },
    {
      id: 'RF-13',
      async run(cleanup) {
        await ctl('R1', 'drop-after-write');
        const ws1 = await openWs(ports.R1, cleanup);
        const ev = makeEvent({ kind: 30020 });
        ws1.send(['EVENT', ev]);
        await ws1.waitClose(3000);
        assert(ws1.messages.length === 0, `expected no OK before drop, got ${JSON.stringify(ws1.messages)}`);

        const ws2 = await openWs(ports.R1, cleanup);
        ws2.send(['REQ', 'rf13', { ids: [ev.id] }]);
        const events = await collectUntilEose(ws2, 'rf13');
        assert(events.length === 1 && events[0].id === ev.id, `expected stored event ${ev.id}, got ${events.length}`);
      },
    },
    {
      id: 'RF-14',
      async run(cleanup) {
        await ctl('R1', 'closed-req rate-limited');
        const ws = await openWs(ports.R1, cleanup);
        ws.send(['REQ', 'rf14', { kinds: [30021] }]);
        const msg = await ws.nextMessage(3000);
        assert(
          msg[0] === 'CLOSED' && msg[1] === 'rf14' && msg[2] === 'rate-limited: test',
          `expected ["CLOSED","rf14","rate-limited: test"], got ${JSON.stringify(msg)}`,
        );
        await ws.expectNoMessage(500);
      },
    },

    // --- NIP-01 (12 cases) ---
    {
      id: 'NIP01-EVENT-OK',
      async run(cleanup) {
        const ws = await openWs(ports.R1, cleanup);
        const ev = makeEvent({ kind: 40001 });
        await publishAndAssertOk(ws, ev);

        ws.send(['EVENT', ev]);
        const dup = await ws.nextMessage(3000);
        assert(
          dup[0] === 'OK' && dup[1] === ev.id && dup[2] === true && dup[3] === 'duplicate: test',
          `expected duplicate OK, got ${JSON.stringify(dup)}`,
        );
      },
    },
    {
      id: 'NIP01-EOSE',
      async run(cleanup) {
        const ws = await openWs(ports.R1, cleanup);
        const kind = 40002;
        const ev1 = makeEvent({ kind, created_at: 1700000001 });
        const ev2 = makeEvent({ kind, created_at: 1700000002 });
        await publishAndAssertOk(ws, ev1);
        await publishAndAssertOk(ws, ev2);

        ws.send(['REQ', 'n-eose', { kinds: [kind] }]);
        const events = await collectUntilEose(ws, 'n-eose');
        assert(events.length === 2, `expected 2 events before EOSE, got ${events.length}`);
        const ids = new Set(events.map((e) => e.id));
        assert(ids.has(ev1.id) && ids.has(ev2.id), 'missing expected events');
      },
    },
    {
      id: 'NIP01-LIVE',
      async run(cleanup) {
        const kind = 40003;
        const ws1 = await openWs(ports.R1, cleanup);
        ws1.send(['REQ', 'n-live', { kinds: [kind] }]);
        const initial = await collectUntilEose(ws1, 'n-live');
        assert(initial.length === 0, `expected 0 initial events, got ${initial.length}`);

        const ws2 = await openWs(ports.R1, cleanup);
        const ev = makeEvent({ kind });
        await publishAndAssertOk(ws2, ev);

        const live = await ws1.nextMessage(3000);
        assert(
          live[0] === 'EVENT' && live[1] === 'n-live' && live[2]?.id === ev.id,
          `expected live EVENT ${ev.id}, got ${JSON.stringify(live)}`,
        );
      },
    },
    {
      id: 'NIP01-IDS',
      async run(cleanup) {
        const ws = await openWs(ports.R1, cleanup);
        const kind = 40004;
        const target = makeEvent({ kind });
        const other = makeEvent({ kind });
        await publishAndAssertOk(ws, target);
        await publishAndAssertOk(ws, other);

        ws.send(['REQ', 'n-ids', { ids: [target.id] }]);
        const events = await collectUntilEose(ws, 'n-ids');
        assert(events.length === 1 && events[0].id === target.id, `expected only ${target.id}, got ${events.length}`);
      },
    },
    {
      id: 'NIP01-KINDS',
      async run(cleanup) {
        const ws = await openWs(ports.R1, cleanup);
        const k1 = 40005;
        const k2 = 40006;
        const target = makeEvent({ kind: k1 });
        const other = makeEvent({ kind: k2 });
        await publishAndAssertOk(ws, target);
        await publishAndAssertOk(ws, other);

        ws.send(['REQ', 'n-kinds', { kinds: [k1] }]);
        const events = await collectUntilEose(ws, 'n-kinds');
        assert(events.length === 1 && events[0].id === target.id, `expected only kind ${k1}, got ${events.length}`);
      },
    },
    {
      id: 'NIP01-AUTHORS',
      async run(cleanup) {
        const ws = await openWs(ports.R1, cleanup);
        const kind = 40007;
        const p1 = randHex(32);
        const p2 = randHex(32);
        const target = makeEvent({ kind, pubkey: p1 });
        const other = makeEvent({ kind, pubkey: p2 });
        await publishAndAssertOk(ws, target);
        await publishAndAssertOk(ws, other);

        ws.send(['REQ', 'n-authors', { authors: [p1] }]);
        const events = await collectUntilEose(ws, 'n-authors');
        assert(events.length === 1 && events[0].id === target.id, `expected only author ${p1}, got ${events.length}`);
      },
    },
    {
      id: 'NIP01-TAG-H',
      async run(cleanup) {
        const ws = await openWs(ports.R1, cleanup);
        const kind = 40008;
        const target = makeEvent({ kind, tags: [['h', 'grp-h-match', 'extra']] });
        const other = makeEvent({ kind, tags: [['h', 'grp-h-other']] });
        await publishAndAssertOk(ws, target);
        await publishAndAssertOk(ws, other);

        ws.send(['REQ', 'n-tag-h', { '#h': ['grp-h-match'] }]);
        const events = await collectUntilEose(ws, 'n-tag-h');
        assert(events.length === 1 && events[0].id === target.id, `expected #h match only, got ${events.length}`);
      },
    },
    {
      id: 'NIP01-TAG-P',
      async run(cleanup) {
        const ws = await openWs(ports.R1, cleanup);
        const kind = 40009;
        const pVal = randHex(32);
        const target = makeEvent({ kind, tags: [['p', pVal]] });
        const other = makeEvent({ kind, tags: [['p', randHex(32)]] });
        await publishAndAssertOk(ws, target);
        await publishAndAssertOk(ws, other);

        ws.send(['REQ', 'n-tag-p', { '#p': [pVal] }]);
        const events = await collectUntilEose(ws, 'n-tag-p');
        assert(events.length === 1 && events[0].id === target.id, `expected #p match only, got ${events.length}`);
      },
    },
    {
      id: 'NIP01-TAG-D',
      async run(cleanup) {
        const ws = await openWs(ports.R1, cleanup);
        const kind = 40010;
        const target = makeEvent({ kind, tags: [['d', 'd-tag-match']] });
        const other = makeEvent({ kind, tags: [['d', 'd-tag-other']] });
        await publishAndAssertOk(ws, target);
        await publishAndAssertOk(ws, other);

        ws.send(['REQ', 'n-tag-d', { '#d': ['d-tag-match'] }]);
        const events = await collectUntilEose(ws, 'n-tag-d');
        assert(events.length === 1 && events[0].id === target.id, `expected #d match only, got ${events.length}`);
      },
    },
    {
      id: 'NIP01-SINCE',
      async run(cleanup) {
        const ws = await openWs(ports.R1, cleanup);
        const kind = 40011;
        const base = 1700001000;
        const older = makeEvent({ kind, created_at: base - 1 });
        const exact = makeEvent({ kind, created_at: base });
        const newer = makeEvent({ kind, created_at: base + 10 });
        await publishAndAssertOk(ws, older);
        await publishAndAssertOk(ws, exact);
        await publishAndAssertOk(ws, newer);

        ws.send(['REQ', 'n-since', { kinds: [kind], since: base }]);
        const events = await collectUntilEose(ws, 'n-since');
        assert(events.length === 2, `expected 2 events (since inclusive), got ${events.length}`);
        assert(events[0].id === newer.id && events[1].id === exact.id, 'unexpected event order or set for since');
      },
    },
    {
      id: 'NIP01-LIMIT',
      async run(cleanup) {
        const ws = await openWs(ports.R1, cleanup);
        const kind = 40012;
        const tsList = [1700002001, 1700002005, 1700002002, 1700002004, 1700002003];
        const byTs = new Map();
        for (const ts of tsList) {
          const ev = makeEvent({ kind, created_at: ts });
          byTs.set(ts, ev);
          await publishAndAssertOk(ws, ev);
        }

        ws.send(['REQ', 'n-limit', { kinds: [kind], limit: 2 }]);
        const events = await collectUntilEose(ws, 'n-limit');
        assert(events.length === 2, `expected 2 events with limit:2, got ${events.length}`);
        assert(
          events[0].id === byTs.get(1700002005).id && events[1].id === byTs.get(1700002004).id,
          `expected newest 2 in descending order, got timestamps ${events.map((e) => e.created_at).join(',')}`,
        );
      },
    },
    {
      id: 'NIP01-CLOSE',
      async run(cleanup) {
        const kind = 40013;
        const ws1 = await openWs(ports.R1, cleanup);
        ws1.send(['REQ', 'n-close', { kinds: [kind] }]);
        await collectUntilEose(ws1, 'n-close');

        ws1.send(['CLOSE', 'n-close']);
        // Give the server a brief moment to process CLOSE before publishing on ws2
        await sleep(50);

        const ws2 = await openWs(ports.R1, cleanup);
        const ev = makeEvent({ kind });
        await publishAndAssertOk(ws2, ev);

        await ws1.expectNoMessage(500);
      },
    },
  ];
}

async function runCaseWithTimeout(testCase) {
  const cleanupList = [];
  let timer = null;
  try {
    await Promise.race([
      testCase.run(cleanupList),
      new Promise((_, reject) => {
        timer = setTimeout(() => reject(new Error(`timeout after ${CASE_TIMEOUT_MS}ms`)), CASE_TIMEOUT_MS);
      }),
    ]);
  } finally {
    if (timer) clearTimeout(timer);
    for (const fn of cleanupList) {
      try {
        fn();
      } catch {
        // ignore cleanup error
      }
    }
  }
}

async function main() {
  let serverProc = null;
  let passed = 0;
  let total = 0;

  try {
    const { child, ports } = await startServerProcess();
    serverProc = child;

    const cases = buildCases(ports);
    total = cases.length;

    for (const testCase of cases) {
      try {
        await sendCtl(ports.ctl, 'all', 'reset');
        await sendCtl(ports.ctl, 'all', 'up');
        await sendCtl(ports.ctl, 'all', 'wipe');
      } catch (err) {
        const reason = String(err.message || err).replace(/\s+/g, ' ');
        process.stdout.write(`bad ${testCase.id}: reset failed: ${reason}\n`);
        continue;
      }

      try {
        await runCaseWithTimeout(testCase);
        passed++;
        process.stdout.write(`ok ${testCase.id}\n`);
      } catch (err) {
        const reason = String(err?.message || err).replace(/\s+/g, ' ');
        process.stdout.write(`bad ${testCase.id}: ${reason}\n`);
      }
    }
  } finally {
    await stopServerProcess(serverProc);
  }

  process.stdout.write(`relay selftest ${passed}/${total}\n`);
  process.exit(passed === total && total > 0 ? 0 : 1);
}

main().catch((err) => {
  process.stderr.write(`${err.stack || err.message}\n`);
  process.exit(1);
});
