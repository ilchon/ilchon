import { spawn, execFileSync } from 'node:child_process';
import { closeSync, existsSync, openSync } from 'node:fs';
import { copyFile, lstat, mkdir, mkdtemp, readFile, rename, rm, writeFile } from 'node:fs/promises';
import { constants } from 'node:os';
import path from 'node:path';
import { setTimeout as delay } from 'node:timers/promises';
import { playwrightLists, reportReleaseResult } from '../e2e_web/release_results.mjs';

const repo = process.cwd();
const record = path.resolve(process.argv[2]);
const config = 'tool/e2e_web/playwright.config.ts';
const firstBuild = path.join(record, 'first-build-ready');
const env = { ...process.env };
if (env.E2E_PROGRESS_FILE) env.E2E_PROGRESS_FILE = path.resolve(env.E2E_PROGRESS_FILE);
if (env.MDK_FACADE_DIST) env.MDK_FACADE_DIST = path.resolve(repo, 'apps/ilchon_web', env.MDK_FACADE_DIST);
const active = new Set();
let interruption;
let remainingCleanup;

function signalGroup(pid, signal) {
  try {
    process.kill(-pid, signal);
  } catch (error) {
    if (error.code !== 'ESRCH') throw error;
  }
}

for (const signal of ['SIGINT', 'SIGTERM', 'SIGHUP']) {
  process.on(signal, () => {
    if (interruption) return;
    interruption = signal;
    const interruptedGroups = [...active];
    for (const pid of interruptedGroups) signalGroup(pid, signal);
    remainingCleanup = delay(2000).then(() => {
      for (const pid of interruptedGroups) signalGroup(pid, 'SIGKILL');
    });
  });
}

function run(command, args, log, options = {}) {
  if (interruption) return Promise.resolve(1);
  const fd = openSync(path.join(record, log), 'w', 0o600);
  const child = spawn(command, args, {
    detached: true, stdio: ['ignore', fd, fd], cwd: options.cwd ?? repo, env: options.env ?? env,
  });
  closeSync(fd);
  if (child.pid) active.add(child.pid);
  return new Promise(resolve => {
    child.once('close', (code, signal) => {
      active.delete(child.pid);
      resolve(code ?? (signal ? 128 + constants.signals[signal] : 1));
    });
    child.once('error', () => resolve(127));
  });
}

async function copyWorkspace(workspace) {
  // Copy only Dart build inputs. Keep the checkout, SDK caches, npm and evidence in place.
  const files = execFileSync('git', ['ls-files', '-z', '--cached', '--others', '--exclude-standard', '--',
    '.fvmrc', 'pubspec.yaml', 'pubspec.lock', 'analysis_options.yaml', 'apps/ilchon_web', 'packages',
    'tool/pinned.sh', 'tool/stage_fallback_fonts.sh', 'tool/sw_manifest.dart',
  ], { cwd: repo, encoding: 'utf8' }).split('\0').filter(Boolean);
  for (const file of new Set(files)) {
    if (file.startsWith('apps/ilchon_web/web/mdk/')) continue; // pinned.sh stages its own MDK.
    const source = path.join(repo, file);
    const entry = await lstat(source).catch(error => {
      if (error.code !== 'ENOENT') throw error;
    });
    if (!entry) continue; // A tracked file may be deleted in the caller's worktree.
    if (!entry.isFile()) throw new Error('Non-regular Dart workspace input');
    const destination = path.join(workspace, file);
    await mkdir(path.dirname(destination), { recursive: true });
    await copyFile(source, destination);
  }
}

function shardEnvironment(shard, extra) {
  return {
    ...env,
    E2E_EVIDENCE_ROOT: record,
    E2E_RUN_ID: shard,
    E2E_BLOB_FILE: path.join(record, shard, 'blob', 'report.zip'),
    ...extra,
  };
}

function executeShard(shard, extra) {
  const list = path.join(record, `shard-${shard}.txt`);
  return run('pnpm', ['exec', 'playwright', 'test', '-c', config, '--workers=1', '--test-list', list],
    `${shard}/playwright.log`, { env: shardEnvironment(shard, extra) });
}

async function executeB(a) {
  let aFinished = false;
  a.then(() => { aFinished = true; });
  while (!interruption && !aFinished && !existsSync(firstBuild)) await delay(250);
  if (interruption) return 1;

  if (!aFinished && env.E2E_ADMIT_SECOND) {
    const admission = await run(env.E2E_ADMIT_SECOND, [], 'B/admission.log');
    if (interruption) return 1;
    if (admission !== 0) {
      console.log('Flutter release scenarios: shard B waiting for A');
      await a;
    }
  }
  if (interruption) return 1;
  console.log(`Flutter release scenarios: shard B starting (${aFinished ? 'serial' : 'parallel'})`);
  const workspace = await mkdtemp(path.join(record, 'dart-workspace-'));
  try {
    await copyWorkspace(workspace);
    const commit = execFileSync('git', ['rev-parse', '--short', 'HEAD'], { cwd: repo, encoding: 'utf8' }).trim();
    const pub = await run('bash', ['tool/pinned.sh', 'flutter', 'pub', 'get', '--offline', '--enforce-lockfile'],
      'B/pub.log', { cwd: workspace });
    if (pub !== 0 || interruption) return pub || 1;
    return await executeShard('B', {
      E2E_BUILD_WORKSPACE: workspace, E2E_BUILD_V2: '0', E2E_BUILD_SCHEMA_V2: '0', E2E_BUILD_CHANNEL_RESET: '0',
      E2E_APP_COMMIT: commit,
      E2E_PREBUILT_CORE_JS: existsSync(firstBuild) ? path.join(repo, 'apps/ilchon_web/web/core_js.js') : '',
    });
  } finally {
    await remainingCleanup;
    await rm(workspace, { recursive: true, force: true });
  }
}

async function main() {
  const listStatus = await run('pnpm', ['exec', 'playwright', 'test', '-c', config, '--list',
    '--reporter=json', '--grep', '\\b(R[1-7] |FAULT-|MEASURE-)'], 'scenarios.json');
  if (listStatus !== 0 || interruption) return listStatus || 1;
  const lists = playwrightLists(JSON.parse(await readFile(path.join(record, 'scenarios.json'), 'utf8')));
  for (const [shard, list] of Object.entries(lists)) {
    await writeFile(path.join(record, `shard-${shard}.txt`), list);
    await mkdir(path.join(record, shard));
  }
  const pub = await run('bash', ['tool/pinned.sh', 'flutter', 'pub', 'get', '--offline', '--enforce-lockfile'], 'pub.log');
  if (pub !== 0 || interruption) return pub || 1;
  const a = executeShard('A', { E2E_FIRST_BUILD_READY: firstBuild });
  const statuses = await Promise.allSettled([a, executeB(a)]);
  if (interruption) return 1;

  const [statusA, statusB] = statuses.map(status => status.status === 'fulfilled' ? status.value : 1);
  console.log(`Flutter release scenarios: shard exits A=${statusA} B=${statusB}`);
  const blobs = path.join(record, 'blobs');
  await mkdir(blobs);
  for (const shard of ['A', 'B']) {
    const evidenceFile = path.join(record, shard, 'blob', 'report.zip');
    if (!existsSync(evidenceFile)) {
      console.error(`Flutter release scenarios: missing Playwright report for shard ${shard}`);
      return 1;
    }
    await rename(evidenceFile, path.join(blobs, `${shard}.zip`));
  }
  const mergeEnv = { ...env };
  delete mergeEnv.E2E_PROGRESS_FILE; // Live events were already recorded by each shard.
  const merge = await run('pnpm', ['exec', 'playwright', 'merge-reports', '-c', config, blobs],
    'playwright.log', { env: mergeEnv });
  if (interruption) return 1;
  return reportReleaseResult(path.join(record, 'summary.json'), 'full', statusA || statusB || merge);
}

try {
  process.exitCode = await main();
} catch {
  console.error('Flutter release scenarios: could not prepare or combine shard evidence');
  process.exitCode = 1;
} finally {
  await remainingCleanup;
  if (interruption) process.exitCode = 128 + constants.signals[interruption];
}
