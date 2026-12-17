import { spawn } from 'node:child_process';
import { createReadStream } from 'node:fs';
import { copyFile, mkdir, readFile, rename, stat, writeFile } from 'node:fs/promises';
import http from 'node:http';
import { homedir } from 'node:os';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { startRelays } from '../mdk/relay/server.mjs';

export const repoRoot = fileURLToPath(new URL('../..', import.meta.url));
const types = { '.html': 'text/html; charset=utf-8', '.js': 'application/javascript', '.mjs': 'application/javascript', '.wasm': 'application/wasm', '.json': 'application/json', '.png': 'image/png', '.woff2': 'font/woff2' };

async function command(bin, args, cwd, log, env = process.env) {
  await new Promise((resolve, reject) => {
    const child = spawn(bin, args, { cwd, env, stdio: ['ignore', 'pipe', 'pipe'] });
    const timer = setTimeout(() => child.kill('SIGTERM'), 8 * 60_000);
    let output = '';
    for (const stream of [child.stdout, child.stderr]) stream.on('data', chunk => { output += chunk; });
    child.once('error', reject);
    child.once('close', async code => {
      clearTimeout(timer);
      try {
        await writeFile(log, output);
        if (code === 0) resolve();
        else reject(new Error(`${bin} exited ${code}; see ${log}\n${output.slice(-2500)}`));
      } catch (error) { reject(error); }
    });
  });
}

function storedEvents(url) {
  return new Promise(resolve => {
    const socket = new WebSocket(url);
    const events = new Map();
    let settled = false;
    const finish = available => {
      if (settled) return;
      settled = true;
      clearTimeout(timer);
      socket.close();
      resolve({ available, events: available ? [...events.values()] : null });
    };
    const timer = setTimeout(() => finish(false), 2000);
    socket.onopen = () => socket.send(JSON.stringify(['REQ', 'e2e-count', {}]));
    socket.onmessage = ({ data }) => {
      const message = JSON.parse(data);
      if (message[0] === 'EVENT') {
        const event = message[2];
        events.set(event.id, {
          id: event.id,
          kind: event.kind,
          ...(event.kind === 445 ? { group: event.tags.find(tag => tag[0] === 'h')?.[1], createdAtS: event.created_at } : {}),
        });
      }
      if (message[0] === 'EOSE') finish(true);
    };
    socket.onerror = () => finish(false);
    socket.onclose = () => finish(false);
  });
}

export async function assertReleaseBuilds(roots) {
  for (const root of roots) {
    try {
      await stat(path.join(root, '.mdk-conformance-build.json'));
    } catch (error) {
      if (error.code === 'ENOENT') continue;
      throw error;
    }
    throw new Error(`G2 conformance build at ${root} cannot run release scenarios. Select a deployment build or let the release runner build it.`);
  }
}

export async function launch(options = {}) {
  const runId = options.runId ?? `${new Date().toISOString().replace(/[:.]/g, '-')}-${process.pid}`;
  if (!/^[a-zA-Z0-9_-]+$/.test(runId)) throw new Error('Invalid E2E_RUN_ID');
  const evidenceDir = path.resolve(options.evidenceRoot ?? process.env.E2E_EVIDENCE_ROOT ?? path.join(homedir(), 'e2e-evidence'), runId);
  const core = options.core ?? 'demo';
  if (!['demo', 'real'].includes(core)) throw new Error('E2E_CORE must be demo or real');
  const perProfileBuilds = options.perProfileBuilds ?? (process.env.E2E_BROWSER === 'webkit');
  const buildKind = core === 'real' ? 'deploy' : options.buildKind ?? 'test';
  if (options.buildV2 && options.webRootV2) throw new Error('Choose E2E_BUILD_V2 or E2E_WEB_ROOT_V2, not both');
  if (options.buildSchemaV2 && core !== 'real') throw new Error('E2E_BUILD_SCHEMA_V2 requires real mode');
  if (options.buildChannelReset && (core !== 'real' || options.channelResetRoot)) {
    throw new Error('E2E_BUILD_CHANNEL_RESET requires real mode and no E2E_WEB_ROOT_CHANNEL_RESET');
  }
  if (core === 'real' && !options.mdkConformance) {
    await assertReleaseBuilds([options.webRoot, options.webRootV2, options.channelResetRoot].filter(Boolean));
  }
  await mkdir(evidenceDir, { recursive: true });
  const relay = await startRelays();
  const ports = relay.ports;
  const relays = ['R1', 'R2', 'R3'].map(name => `ws://127.0.0.1:${ports[name]}`);
  const webRoot = path.resolve(options.webRoot ?? path.join(evidenceDir, 'build'));
  const buildArgs = [
    'build', 'web', '--no-pub', '--no-web-resources-cdn',
    ...(options.wasm ? ['--wasm'] : []),
    '--build-number=1',
    ...(options.appCommit ? [`--dart-define=ILCHON_COMMIT=${options.appCommit}`] : []),
    ...(core === 'demo' ? [`--dart-define=ILCHON_BUILD=${buildKind}`] : []),
    `--dart-define=ILCHON_TEST_RELAYS=${relays.join(',')}`,
    `--output=${webRoot}`,
  ];
  const versions = { '1': webRoot };
  if (options.webRootV2) versions['2'] = path.resolve(options.webRootV2);
  if (options.buildV2) versions['2'] = path.join(evidenceDir, 'build-v2');
  if (options.buildSchemaV2) versions['schema-v2'] = path.join(evidenceDir, 'build-schema-v2');
  if (options.channelResetRoot) versions['channel-reset'] = path.resolve(options.channelResetRoot);
  if (options.buildChannelReset) versions['channel-reset'] = path.join(evidenceDir, 'build-channel-reset');
  const buildArgsV2 = [...buildArgs.filter(arg => !arg.startsWith('--output=') && !arg.startsWith('--build-number=')), '--build-number=2', `--output=${versions['2'] ?? path.join(evidenceDir, 'build-v2')}`];
  const schemaV2Args = options.buildSchemaV2
    ? [...buildArgsV2.filter(arg => !arg.startsWith('--output=')), '--target=lib/main_format_test.dart', `--output=${versions['schema-v2']}`]
    : null;
  const channelResetArgs = options.buildChannelReset
    ? [...buildArgs.filter(arg => !arg.startsWith('--output=')), '--dart-define=ILCHON_TEST_RESET_CHANNELS=true', `--output=${versions['channel-reset']}`]
    : null;
  const buildEnv = options.mdkFacadeDist ? { ...process.env, MDK_FACADE_DIST: options.mdkFacadeDist } : process.env;
  const workspace = options.buildWorkspace ?? repoRoot;
  const pinned = path.join(workspace, 'tool/pinned.sh');
  const app = path.join(workspace, 'apps/ilchon_web');
  const build = (args, suffix = '') => {
    return command('bash', [pinned, 'flutter', '--suppress-analytics', ...args], app, path.join(evidenceDir, `flutter${suffix}-build.log`), buildEnv);
  };
  const servers = [];
  let session;
  let closing;
  const sockets = new Set();
  const persist = async () => {
    const temporary = path.join(evidenceDir, 'session.json.tmp');
    await writeFile(temporary, JSON.stringify(session, null, 2));
    await rename(temporary, path.join(evidenceDir, 'session.json'));
  };
  const relayEvents = async () => Object.fromEntries(await Promise.all(relays.map(async (url, i) => [`R${i + 1}`, await storedEvents(url)])));
  const relayStats = async () => Object.fromEntries(Object.entries(await relayEvents()).map(([name, value]) => [name, { available: value.available, acceptedUniqueEvents: value.events?.length ?? null }]));
  const close = () => {
    if (closing) return closing;
    closing = (async () => {
      try {
        const counts = await relayStats();
        await writeFile(path.join(evidenceDir, 'relay-events.json'), JSON.stringify({ measurement: 'distinct events accepted and retained by each test relay; excludes duplicate submissions and rejected events', relays: counts }, null, 2));
      } finally {
        for (const socket of sockets) socket.destroy();
        await Promise.all(servers.map(server => new Promise(resolve => server.close(resolve))));
        await relay.close();
        if (session) { session.cleanedUp = true; session.closedAt = new Date().toISOString(); await persist(); }
      }
    })();
    return closing;
  };
  const openServer = async () => {
    let selectedVersion = '1';
    const server = http.createServer(async (req, res) => {
      const json = (status, value) => { res.writeHead(status, { 'content-type': 'application/json' }); res.end(JSON.stringify(value)); };
      if (req.url === '/__e2e/session') return json(200, session);
      if (req.url === '/__e2e/stats') return json(200, await relayStats());
      if (req.url === '/__e2e/events') return json(200, await relayEvents());
      if (req.url === '/__e2e/build' && req.method === 'POST') {
        try {
          let body = '';
          for await (const chunk of req) { body += chunk; if (body.length > 1024) throw new Error('too large'); }
          const { version } = JSON.parse(body);
          if (typeof version !== 'string' || !Object.hasOwn(versions, version)) return json(400, { error: 'Requested build is unavailable' });
          // WebKit can request service worker updates without the build cookie.
          if (perProfileBuilds) selectedVersion = version;
          else res.setHeader('set-cookie', `e2e-build=${version}; Path=/; HttpOnly; SameSite=Strict`);
          return json(200, { version });
        } catch { return json(400, { error: 'Invalid build selection' }); }
      }
      if (req.url === '/__e2e/cleanup' && req.method === 'POST') {
        json(200, { ok: true });
        setImmediate(() => close().catch(error => { process.stderr.write(`${error}\n`); process.exitCode = 1; }));
        return;
      }
      let pathname;
      try { pathname = decodeURIComponent((req.url ?? '/').split('?')[0]); }
      catch { res.writeHead(400); res.end(); return; }
      const version = perProfileBuilds
        ? selectedVersion
        : /(?:^|;\s*)e2e-build=([^;]+)/.exec(req.headers.cookie ?? '')?.[1] ?? '1';
      const selectedRoot = versions[version] ?? webRoot;
      const target = path.resolve(selectedRoot, `.${pathname === '/' ? '/index.html' : pathname}`);
      if (!target.startsWith(`${selectedRoot}${path.sep}`)) { res.writeHead(403); res.end(); return; }
      try {
        const entry = await stat(target);
        if (!entry.isFile()) throw new Error('not a file');
        res.writeHead(200, { 'content-type': types[path.extname(target)] ?? 'application/octet-stream', 'cache-control': 'no-store', 'x-e2e-build': version });
        if (req.method === 'HEAD') res.end();
        else createReadStream(target).on('error', () => res.destroy()).pipe(res);
      } catch { res.writeHead(404); res.end(); }
    });
    servers.push(server);
    server.on('connection', socket => { sockets.add(socket); socket.once('close', () => sockets.delete(socket)); });
    await new Promise((resolve, reject) => { server.once('error', reject); server.listen(0, '127.0.0.1', resolve); });
    return `http://127.0.0.1:${server.address().port}`;
  };
  try {
    const buildV1 = options.build !== false && !options.webRoot;
    if (buildV1 || options.buildV2 || schemaV2Args || channelResetArgs) {
      const web = path.join(app, 'web');
      if (options.prebuiltCoreJs) {
        await copyFile(options.prebuiltCoreJs, path.join(web, 'core_js.js'));
      } else {
        await command(path.join(repoRoot, 'node_modules/.bin/vite'), ['build', '--config', 'core_js/vite.config.ts', '--configLoader', 'runner'], repoRoot, path.join(evidenceDir, 'core-js-build.log'), { ...process.env, CORE_JS_OUT: web });
      }
    }
    if (buildV1) await build(buildArgs);
    if (buildV1 && options.firstBuildReady) await writeFile(options.firstBuildReady, '');
    // Test builds skip the deploy path in tool/pinned.sh, which is what stages the
    // same-origin fallback fonts that web/flutter_bootstrap.js loads.
    if (buildV1 && core === 'demo') {
      await command('bash', [path.join(repoRoot, 'tool/stage_fallback_fonts.sh'), path.join(webRoot, 'fonts/fallback')], repoRoot, path.join(evidenceDir, 'fallback-fonts.log'));
    }
    if (options.buildV2) await build(buildArgsV2, '-v2');
    if (schemaV2Args) await build(schemaV2Args, '-schema-v2');
    if (channelResetArgs) await build(channelResetArgs, '-channel-reset');
    for (const root of Object.values(versions)) await stat(path.join(root, 'index.html'));
    const baseURL = await openServer();
    const deviceAURL = perProfileBuilds ? await openServer() : undefined;
    session = { runId, baseURL, deviceAURL, evidenceDir, webRoot, versions, core, buildKind, ports, relays, buildArgs, buildArgsV2: options.buildV2 ? buildArgsV2 : null, schemaV2Args, channelResetArgs, startedAt: new Date().toISOString(), cleanedUp: false,
      relayBuildInput: options.webRoot ? 'external build: must already use this session’s relays' : core === 'real' ? 'deployment build uses the session’s relays for MDK' : 'DemoCore never connects',
      browser: 'Browser plugin not available; Playwright',
    };
    await persist();
    return { ...session, relayStats, relayEvents, close, control: async (cmd, target = 'all') => {
      const result = await fetch(`http://127.0.0.1:${ports.ctl}/ctl`, { method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify({ relay: target, cmd }) });
      const body = await result.json();
      if (!body.ok) throw new Error(body.error);
    } };
  } catch (error) { await close(); throw error; }
}

export async function readSession(filename = process.env.E2E_SESSION) {
  if (!filename) throw new Error('E2E_SESSION is required');
  const session = JSON.parse(await readFile(filename, 'utf8'));
  if (session.cleanedUp) throw new Error('Session has already been cleaned up');
  return session;
}
