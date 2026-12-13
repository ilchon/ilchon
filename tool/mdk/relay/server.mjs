import http from 'node:http';
import path from 'node:path';
import fs from 'node:fs';
import { fileURLToPath } from 'node:url';
import { WebSocket, WebSocketServer } from 'ws';

const MAX_MESSAGE_BYTES = 1024 * 1024; // 1 MiB
const HEX64_LOWER = /^[0-9a-f]{64}$/;
const HEX64_ANY = /^[0-9a-fA-F]{64}$/;
const TAG_FILTER_KEY = /^#[a-zA-Z]$/;

function isPlainObject(v) {
  return v !== null && typeof v === 'object' && !Array.isArray(v);
}

function isValidEvent(ev) {
  if (!isPlainObject(ev)) return false;
  if (typeof ev.id !== 'string' || !HEX64_LOWER.test(ev.id)) return false;
  if (typeof ev.pubkey !== 'string' || !HEX64_ANY.test(ev.pubkey)) return false;
  if (typeof ev.created_at !== 'number' || !Number.isInteger(ev.created_at)) return false;
  if (typeof ev.kind !== 'number' || !Number.isInteger(ev.kind)) return false;
  if (!Array.isArray(ev.tags)) return false;
  for (const tag of ev.tags) {
    if (!Array.isArray(tag)) return false;
    for (const item of tag) {
      if (typeof item !== 'string') return false;
    }
  }
  if (typeof ev.content !== 'string') return false;
  if (typeof ev.sig !== 'string') return false;
  return true;
}

function matchesFilter(ev, filter) {
  if (filter.ids !== undefined) {
    if (!Array.isArray(filter.ids) || !filter.ids.includes(ev.id)) return false;
  }
  if (filter.authors !== undefined) {
    if (!Array.isArray(filter.authors) || !filter.authors.includes(ev.pubkey)) return false;
  }
  if (filter.kinds !== undefined) {
    if (!Array.isArray(filter.kinds) || !filter.kinds.includes(ev.kind)) return false;
  }
  if (filter.since !== undefined) {
    if (typeof filter.since !== 'number' || ev.created_at < filter.since) return false;
  }
  if (filter.until !== undefined) {
    if (typeof filter.until !== 'number' || ev.created_at > filter.until) return false;
  }
  for (const key of Object.keys(filter)) {
    if (TAG_FILTER_KEY.test(key)) {
      const vals = filter[key];
      if (!Array.isArray(vals)) return false;
      const tagName = key.slice(1);
      let matched = false;
      for (const tag of ev.tags) {
        if (tag.length >= 2 && tag[0] === tagName && vals.includes(tag[1])) {
          matched = true;
          break;
        }
      }
      if (!matched) return false;
    }
  }
  return true;
}

function compareEvents(a, b) {
  if (a.created_at !== b.created_at) {
    return b.created_at - a.created_at;
  }
  return a.id < b.id ? -1 : a.id > b.id ? 1 : 0;
}

class WsConnection {
  constructor(relay, socket) {
    this.relay = relay;
    this.socket = socket;
    this.subs = new Map();
    this.closed = false;
    this.sendQueue = [];
    this.sendTimer = null;

    socket.on('message', (data, binary) => {
      if (binary) {
        socket.close(1003);
      } else {
        relay.handleMessage(this, data.toString('utf8'));
      }
    });
    socket.on('ping', (data) => this._enqueue(() => socket.pong(data)));
    socket.on('error', () => this.destroy());
    socket.on('close', () => this._cleanup());
  }

  _cleanup() {
    if (this.closed) return;
    this.closed = true;
    if (this.sendTimer) {
      clearTimeout(this.sendTimer);
      this.sendTimer = null;
    }
    this.sendQueue.length = 0;
    this.subs.clear();
    this.relay.connections.delete(this);
  }

  destroy() {
    this._cleanup();
    this.socket.terminate();
  }

  sendJson(value) {
    this._enqueue(() => this.socket.send(JSON.stringify(value)));
  }

  _enqueue(send) {
    if (this.closed || this.socket.readyState !== WebSocket.OPEN) return;
    const mode = this.relay.mode;
    if (mode.type === 'silent') return;

    const delayMs = mode.type === 'delay' ? mode.ms : 0;
    if (delayMs <= 0 && this.sendQueue.length === 0) {
      this._send(send);
      return;
    }

    this.sendQueue.push({ send, dueAt: performance.now() + delayMs });
    if (!this.sendTimer) this._scheduleFlush();
  }

  _scheduleFlush() {
    if (this.closed || this.sendQueue.length === 0) {
      this.sendTimer = null;
      return;
    }
    const head = this.sendQueue[0];
    const remaining = head.dueAt - performance.now();
    if (remaining <= 0) {
      this.sendQueue.shift();
      this._send(head.send);
      if (!this.closed) {
        this._scheduleFlush();
      }
      return;
    }
    this.sendTimer = setTimeout(() => {
      this.sendTimer = null;
      this._scheduleFlush();
    }, Math.ceil(remaining));
  }

  _send(send) {
    if (this.closed || this.socket.readyState !== WebSocket.OPEN) return;
    try {
      send();
    } catch {
      this.destroy();
    }
  }
}

class RelayInstance {
  constructor(name, host, requestedPort) {
    this.name = name;
    this.host = host;
    this.port = requestedPort;
    this.mode = { type: 'normal' };
    this.eventsById = new Map();
    this.connections = new Set();
    this.rawSockets = new Set();
    this.server = null;
    this.listening = false;
  }

  async start() {
    if (this.listening) return;

    const server = http.createServer((req, res) => {
      if (this.mode.type === 'blackhole') {
        req.socket.setTimeout(0);
        return;
      }
      res.writeHead(400, { 'Content-Type': 'text/plain', Connection: 'close' });
      res.end('Bad Request');
    });
    server.requestTimeout = 0;
    server.headersTimeout = 0;
    server.keepAliveTimeout = 0;

    server.on('connection', (socket) => {
      this.rawSockets.add(socket);
      socket.on('close', () => {
        this.rawSockets.delete(socket);
      });
    });

    const websocketServer = new WebSocketServer({
      noServer: true,
      autoPong: false,
      clientTracking: false,
      maxPayload: MAX_MESSAGE_BYTES,
    });
    server.on('upgrade', (req, socket, head) => {
      if (this.mode.type === 'blackhole') {
        socket.setTimeout(0);
        socket.on('error', () => {});
        return;
      }
      websocketServer.handleUpgrade(req, socket, head, (websocket) => {
        this.connections.add(new WsConnection(this, websocket));
      });
    });

    await new Promise((resolve, reject) => {
      const onError = (err) => {
        server.removeListener('listening', onListening);
        reject(err);
      };
      const onListening = () => {
        server.removeListener('error', onError);
        const addr = server.address();
        this.port = typeof addr === 'object' && addr ? addr.port : this.port;
        this.server = server;
        this.listening = true;
        resolve();
      };
      server.once('error', onError);
      server.once('listening', onListening);
      server.listen(this.port, this.host);
    });
  }

  async stop() {
    if (!this.listening || !this.server) return;
    const server = this.server;
    this.server = null;
    this.listening = false;

    for (const conn of Array.from(this.connections)) {
      conn.destroy();
    }
    this.connections.clear();

    for (const sock of Array.from(this.rawSockets)) {
      if (!sock.destroyed) sock.destroy();
    }
    this.rawSockets.clear();

    await new Promise((resolve) => {
      server.close(() => resolve());
    });
  }

  handleMessage(conn, text) {
    if (this.mode.type === 'silent') {
      return;
    }

    let msg;
    try {
      msg = JSON.parse(text);
    } catch {
      conn.sendJson(['NOTICE', 'invalid: malformed json']);
      return;
    }

    if (!Array.isArray(msg) || msg.length === 0 || typeof msg[0] !== 'string') {
      conn.sendJson(['NOTICE', 'invalid: bad message']);
      return;
    }

    const type = msg[0];
    if (type === 'EVENT') {
      this._handleEvent(conn, msg[1]);
    } else if (type === 'REQ') {
      this._handleReq(conn, msg);
    } else if (type === 'CLOSE') {
      this._handleClose(conn, msg);
    } else {
      conn.sendJson(['NOTICE', `invalid: unknown message type ${type}`]);
    }
  }

  _handleEvent(conn, ev) {
    if (this.mode.type === 'silent') {
      return;
    }

    if (!isValidEvent(ev)) {
      if (isPlainObject(ev) && typeof ev.id === 'string') {
        conn.sendJson(['OK', ev.id, false, 'invalid: bad event']);
      } else {
        conn.sendJson(['NOTICE', 'invalid: bad event']);
      }
      return;
    }

    const mode = this.mode;
    if (mode.type === 'reject') {
      conn.sendJson(['OK', ev.id, false, `${mode.prefix}: test`]);
      return;
    }
    if (mode.type === 'ratelimit') {
      conn.sendJson(['OK', ev.id, false, `rate-limited: ${mode.ms}`]);
      return;
    }
    if (mode.type === 'auth') {
      conn.sendJson(['OK', ev.id, false, 'auth-required: test']);
      return;
    }

    const alreadyExists = this.eventsById.has(ev.id);

    if (mode.type === 'duplicate') {
      if (!alreadyExists) {
        this.eventsById.set(ev.id, ev);
        this._broadcast(ev);
      }
      conn.sendJson(['OK', ev.id, true, 'duplicate: test']);
      return;
    }

    if (mode.type === 'no-ok') {
      if (!alreadyExists) {
        this.eventsById.set(ev.id, ev);
        this._broadcast(ev);
      }
      return;
    }

    if (mode.type === 'drop-after-write') {
      if (!alreadyExists) {
        this.eventsById.set(ev.id, ev);
        this._broadcast(ev, conn);
      }
      conn.destroy();
      return;
    }

    // Normal / delay / blackhole / closed-req
    if (alreadyExists) {
      conn.sendJson(['OK', ev.id, true, 'duplicate: test']);
      return;
    }

    this.eventsById.set(ev.id, ev);
    conn.sendJson(['OK', ev.id, true, '']);
    this._broadcast(ev);
  }

  _broadcast(ev, excludeConn = null) {
    for (const c of this.connections) {
      if (c === excludeConn || c.closed) continue;
      for (const [subId, filters] of c.subs.entries()) {
        if (filters.some((f) => matchesFilter(ev, f))) {
          c.sendJson(['EVENT', subId, ev]);
        }
      }
    }
  }

  _handleReq(conn, msg) {
    if (this.mode.type === 'silent') {
      return;
    }

    if (msg.length < 3 || typeof msg[1] !== 'string' || msg[1].length === 0) {
      conn.sendJson(['NOTICE', 'invalid: bad req']);
      return;
    }

    const subId = msg[1];
    const filters = msg.slice(2);
    for (const f of filters) {
      if (!isPlainObject(f)) {
        conn.sendJson(['NOTICE', 'invalid: bad filter']);
        return;
      }
    }

    if (this.mode.type === 'closed-req') {
      conn.sendJson(['CLOSED', subId, `${this.mode.prefix}: test`]);
      return;
    }

    conn.subs.set(subId, filters);

    const allEvents = Array.from(this.eventsById.values());
    const resultMap = new Map();

    for (const filter of filters) {
      const matched = [];
      for (const ev of allEvents) {
        if (matchesFilter(ev, filter)) {
          matched.push(ev);
        }
      }
      matched.sort(compareEvents);
      let slice = matched;
      if (filter.limit !== undefined) {
        if (typeof filter.limit === 'number' && Number.isInteger(filter.limit)) {
          slice = filter.limit > 0 ? matched.slice(0, filter.limit) : [];
        } else {
          slice = [];
        }
      }
      for (const ev of slice) {
        resultMap.set(ev.id, ev);
      }
    }

    const finalEvents = Array.from(resultMap.values());
    finalEvents.sort(compareEvents);

    for (const ev of finalEvents) {
      conn.sendJson(['EVENT', subId, ev]);
    }
    conn.sendJson(['EOSE', subId]);
  }

  _handleClose(conn, msg) {
    if (msg.length < 2 || typeof msg[1] !== 'string') {
      conn.sendJson(['NOTICE', 'invalid: bad close']);
      return;
    }
    conn.subs.delete(msg[1]);
  }
}

function parseControlCommand(cmdStr) {
  if (typeof cmdStr !== 'string') {
    return { error: 'cmd must be a string' };
  }
  const parts = cmdStr.trim().split(/\s+/).filter(Boolean);
  if (parts.length === 0) {
    return { error: 'empty cmd' };
  }
  const verb = parts[0];

  switch (verb) {
    case 'reset':
    case 'down':
    case 'up':
    case 'silent':
    case 'blackhole':
    case 'auth':
    case 'duplicate':
    case 'no-ok':
    case 'wipe':
    case 'drop-after-write':
      if (parts.length !== 1) return { error: `${verb} takes no arguments` };
      return { action: verb };

    case 'delay': {
      if (parts.length !== 2) return { error: 'delay requires <ms>' };
      const ms = Number(parts[1]);
      if (!Number.isFinite(ms) || ms < 0) return { error: 'invalid delay ms' };
      return { action: 'delay', ms };
    }

    case 'ratelimit': {
      if (parts.length !== 2) return { error: 'ratelimit requires <ms>' };
      const ms = Number(parts[1]);
      if (!Number.isFinite(ms) || ms < 0) return { error: 'invalid ratelimit ms' };
      return { action: 'ratelimit', ms: parts[1] };
    }

    case 'reject': {
      if (parts.length !== 2 || !parts[1]) return { error: 'reject requires <prefix>' };
      return { action: 'reject', prefix: parts[1] };
    }

    case 'closed-req': {
      if (parts.length !== 2 || !parts[1]) return { error: 'closed-req requires <prefix>' };
      return { action: 'closed-req', prefix: parts[1] };
    }

    default:
      return { error: `unknown command: ${verb}` };
  }
}

async function applyControlCommand(relay, parsed) {
  switch (parsed.action) {
    case 'down':
      await relay.stop();
      break;
    case 'up':
      await relay.start();
      break;
    case 'reset':
      relay.mode = { type: 'normal' };
      break;
    case 'silent':
      relay.mode = { type: 'silent' };
      break;
    case 'blackhole':
      relay.mode = { type: 'blackhole' };
      break;
    case 'delay':
      relay.mode = { type: 'delay', ms: parsed.ms };
      break;
    case 'reject':
      relay.mode = { type: 'reject', prefix: parsed.prefix };
      break;
    case 'ratelimit':
      relay.mode = { type: 'ratelimit', ms: parsed.ms };
      break;
    case 'auth':
      relay.mode = { type: 'auth' };
      break;
    case 'duplicate':
      relay.mode = { type: 'duplicate' };
      break;
    case 'no-ok':
      relay.mode = { type: 'no-ok' };
      break;
    case 'wipe':
      relay.eventsById.clear();
      break;
    case 'drop-after-write':
      relay.mode = { type: 'drop-after-write' };
      break;
    case 'closed-req':
      relay.mode = { type: 'closed-req', prefix: parsed.prefix };
      break;
  }
}

function readRequestBody(req) {
  return new Promise((resolve, reject) => {
    const chunks = [];
    let total = 0;
    req.on('data', (chunk) => {
      total += chunk.length;
      if (total > 64 * 1024) {
        reject(new Error('request body too large'));
        req.destroy();
        return;
      }
      chunks.push(chunk);
    });
    req.on('end', () => resolve(Buffer.concat(chunks).toString('utf8')));
    req.on('error', reject);
  });
}

export async function startRelays({ host = '127.0.0.1', ports = [0, 0, 0], ctl = 0 } = {}) {
  const portList = Array.isArray(ports)
    ? [ports[0] ?? 0, ports[1] ?? 0, ports[2] ?? 0]
    : [ports?.R1 ?? 0, ports?.R2 ?? 0, ports?.R3 ?? 0];

  const relays = {
    R1: new RelayInstance('R1', host, portList[0]),
    R2: new RelayInstance('R2', host, portList[1]),
    R3: new RelayInstance('R3', host, portList[2]),
  };

  const ctlSockets = new Set();
  const ctlServer = http.createServer(async (req, res) => {
    const sendJson = (status, body) => {
      const payload = JSON.stringify(body);
      res.writeHead(status, {
        'Content-Type': 'application/json',
        'Content-Length': Buffer.byteLength(payload),
      });
      res.end(payload);
    };

    const urlPath = (req.url || '').split('?')[0];
    if (req.method !== 'POST' || urlPath !== '/ctl') {
      sendJson(400, { ok: false, error: 'expected POST /ctl' });
      return;
    }

    let raw;
    try {
      raw = await readRequestBody(req);
    } catch (err) {
      sendJson(400, { ok: false, error: err.message });
      return;
    }

    let body;
    try {
      body = JSON.parse(raw);
    } catch {
      sendJson(400, { ok: false, error: 'invalid json' });
      return;
    }

    if (!isPlainObject(body)) {
      sendJson(400, { ok: false, error: 'body must be a JSON object' });
      return;
    }

    const { relay: targetName, cmd } = body;
    let targets;
    if (targetName === 'all') {
      targets = [relays.R1, relays.R2, relays.R3];
    } else if (targetName === 'R1' || targetName === 'R2' || targetName === 'R3') {
      targets = [relays[targetName]];
    } else {
      sendJson(400, { ok: false, error: `unknown relay: ${String(targetName)}` });
      return;
    }

    const parsed = parseControlCommand(cmd);
    if (parsed.error) {
      sendJson(400, { ok: false, error: parsed.error });
      return;
    }

    try {
      await Promise.all(targets.map((r) => applyControlCommand(r, parsed)));
      sendJson(200, { ok: true });
    } catch (err) {
      sendJson(500, { ok: false, error: err.message });
    }
  });

  ctlServer.on('connection', (sock) => {
    ctlSockets.add(sock);
    sock.on('close', () => ctlSockets.delete(sock));
  });

  try {
    await Promise.all([relays.R1.start(), relays.R2.start(), relays.R3.start()]);

    const ctlPort = await new Promise((resolve, reject) => {
      const onError = (err) => {
        ctlServer.removeListener('listening', onListening);
        reject(err);
      };
      const onListening = () => {
        ctlServer.removeListener('error', onError);
        const addr = ctlServer.address();
        resolve(typeof addr === 'object' && addr ? addr.port : ctl);
      };
      ctlServer.once('error', onError);
      ctlServer.once('listening', onListening);
      ctlServer.listen(ctl, host);
    });

    const actualPorts = {
      R1: relays.R1.port,
      R2: relays.R2.port,
      R3: relays.R3.port,
      ctl: ctlPort,
    };

    let closed = false;
    async function close() {
      if (closed) return;
      closed = true;
      for (const s of Array.from(ctlSockets)) {
        if (!s.destroyed) s.destroy();
      }
      ctlSockets.clear();
      await Promise.all([
        relays.R1.stop(),
        relays.R2.stop(),
        relays.R3.stop(),
        new Promise((resolve) => ctlServer.close(() => resolve())),
      ]);
    }

    return { ports: actualPorts, close };
  } catch (err) {
    await Promise.all([relays.R1.stop(), relays.R2.stop(), relays.R3.stop()]);
    for (const s of Array.from(ctlSockets)) {
      if (!s.destroyed) s.destroy();
    }
    throw err;
  }
}

function parseCliArgs(argv) {
  let host = '127.0.0.1';
  let ports = [0, 0, 0];
  let ctl = 0;

  for (let i = 0; i < argv.length; i++) {
    const arg = argv[i];
    if (arg === '--host' && i + 1 < argv.length) {
      host = argv[++i];
    } else if (arg.startsWith('--host=')) {
      host = arg.slice('--host='.length);
    } else if (arg === '--ports' && i + 1 < argv.length) {
      const parts = argv[++i].split(',').map((s) => Number(s.trim()));
      if (parts.length !== 3 || parts.some((n) => !Number.isInteger(n) || n < 0 || n > 65535)) {
        throw new Error('--ports must be three comma-separated port numbers');
      }
      ports = parts;
    } else if (arg.startsWith('--ports=')) {
      const parts = arg
        .slice('--ports='.length)
        .split(',')
        .map((s) => Number(s.trim()));
      if (parts.length !== 3 || parts.some((n) => !Number.isInteger(n) || n < 0 || n > 65535)) {
        throw new Error('--ports must be three comma-separated port numbers');
      }
      ports = parts;
    } else if (arg === '--ctl' && i + 1 < argv.length) {
      const n = Number(argv[++i]);
      if (!Number.isInteger(n) || n < 0 || n > 65535) {
        throw new Error('--ctl must be a valid port number');
      }
      ctl = n;
    } else if (arg.startsWith('--ctl=')) {
      const n = Number(arg.slice('--ctl='.length));
      if (!Number.isInteger(n) || n < 0 || n > 65535) {
        throw new Error('--ctl must be a valid port number');
      }
      ctl = n;
    } else {
      throw new Error(`Unknown argument: ${arg}`);
    }
  }

  return { host, ports, ctl };
}

function isDirectExecution() {
  if (!process.argv[1]) return false;
  try {
    return fs.realpathSync(process.argv[1]) === fs.realpathSync(fileURLToPath(import.meta.url));
  } catch {
    return path.resolve(process.argv[1]) === fileURLToPath(import.meta.url);
  }
}

if (isDirectExecution()) {
  (async () => {
    const opts = parseCliArgs(process.argv.slice(2));
    const handle = await startRelays(opts);
    process.stdout.write(`${JSON.stringify(handle.ports)}\n`);

    let shuttingDown = false;
    const shutdown = async () => {
      if (shuttingDown) return;
      shuttingDown = true;
      await handle.close();
      process.exit(0);
    };

    process.on('SIGTERM', shutdown);
    process.on('SIGINT', shutdown);
  })().catch((err) => {
    process.stderr.write(`${err.stack || err.message}\n`);
    process.exit(1);
  });
}
