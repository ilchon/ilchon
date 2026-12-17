// Optional developer feedback. Run from a checkout with resolved Dart dependencies.
// Each run owns its own failed-file snapshot.
import { execFileSync, spawn } from 'node:child_process';
import { readFileSync, realpathSync, renameSync, rmSync, writeFileSync } from 'node:fs';
import path from 'node:path';
import { createInterface } from 'node:readline';
import { fileURLToPath } from 'node:url';

const root = realpathSync(fileURLToPath(new URL('../..', import.meta.url)));
const pinned = path.join(root, 'tool/pinned.sh');
const safePath = /^(?:[a-zA-Z0-9_.-]+\/)*[a-zA-Z0-9_.-]+$/;
const memberTest = /^((?:apps\/ilchon_web|packages\/ilchon_[a-z_]+))\/(test\/(?:[a-zA-Z0-9_.-]+\/)*[a-zA-Z0-9_.-]+_test\.dart)$/;
const toolTest = /^tool\/test\/[a-zA-Z0-9_.-]+_test\.dart$/;
const leafSource = /^((?:apps\/ilchon_web|packages\/ilchon_[a-z_]+))\/lib\/(?:src\/)?(?:[a-zA-Z0-9_.-]+\/)+([a-zA-Z0-9_]+)\.dart$/;
const sharedSource = /\/(?:shared|common|generated)\/|\.(?:g|freezed)\.dart$/;
const required = ['pnpm check:dart', 'pnpm check:flutter'];

function emit(event, detail = {}) {
  process.stdout.write(`${JSON.stringify({ event, ...detail })}\n`);
}

function git(...args) {
  return execFileSync('git', args, { cwd: root, encoding: 'utf8', stdio: ['ignore', 'pipe', 'ignore'] });
}

function paths(...args) {
  return git(...args).split('\0').filter(Boolean);
}

function regularRepoPath(file) {
  if (!safePath.test(file) || file.split('/').some(part => part === '.' || part === '..')) return false;
  const target = path.join(root, file);
  try {
    return realpathSync(target) === target;
  } catch {
    return false;
  }
}

function testCommand(file) {
  if (!toolTest.test(file) && !memberTest.test(file)) return;
  if (!regularRepoPath(file)) return;
  if (toolTest.test(file)) {
    return { cwd: '.', args: ['dart', 'test', '--reporter=json', '--concurrency=1', file] };
  }
  const [, cwd, target] = memberTest.exec(file);
  if (target.startsWith('test/test_realtime/') || target.startsWith('test/no_compile/')) return;
  if (/^\s*@TestOn\s*\(\s*['"](?!vm['"])/m.test(readFileSync(path.join(root, file), 'utf8'))) return;
  const manifest = `${cwd}/pubspec.yaml`;
  if (!regularRepoPath(manifest)) return;
  const flutter = /^\s*sdk:\s*flutter\s*$/m.test(readFileSync(path.join(root, manifest), 'utf8'));
  const args = flutter
    ? ['flutter', 'test', '--no-pub', '--reporter=json', '--concurrency=1', target]
    : ['dart', 'test', '--reporter=json', '--concurrency=1', target];
  return { cwd, args };
}

function relatedTests(file, tracked) {
  const source = leafSource.exec(file);
  if (!source || sharedSource.test(file) || !regularRepoPath(file)) return [];
  const [, member, name] = source;
  const code = readFileSync(path.join(root, file), 'utf8');
  if (/^\s*(?:export|part)\s/m.test(code)) return [];
  const packageUri = `package:${path.basename(member)}/${file.slice(`${member}/lib/`.length)}`;
  return [...tracked].filter(test => {
    if (!test.startsWith(`${member}/test/`) || !test.endsWith(`/${name}_test.dart`) || !testCommand(test)) return false;
    const relativeUri = path.posix.relative(path.posix.dirname(test), file);
    const imports = readFileSync(path.join(root, test), 'utf8').matchAll(/^\s*import\s+['"]([^'"\n]+)['"]/gm);
    return [...imports].some(([, uri]) => uri === packageUri || uri === relativeUri);
  });
}

function parseArgs(args) {
  const options = { '--base': 'HEAD^' };
  const seen = new Set();
  for (let i = 0; i < args.length; i += 2) {
    const [key, value] = args.slice(i, i + 2);
    if (!['--base', '--failed-file'].includes(key) || seen.has(key) || !value || value.startsWith('-')) return;
    seen.add(key);
    options[key] = value;
  }
  if (options['--failed-file'] && !path.isAbsolute(options['--failed-file'])) return;
  return options;
}

function loadPlan(base, head, tracked, history) {
  const selected = new Set(history);
  let needsFull = false;
  let baseline;
  try {
    baseline = git('rev-parse', '--verify', '--end-of-options', `${base}^{commit}`).trim();
    git('merge-base', '--is-ancestor', baseline, head);
  } catch {
    return { selected, needsFull: true, reason: 'unknown_base' };
  }
  const changed = new Set([
    ...paths('diff', '--no-renames', '--name-only', '-z', baseline, head, '--'),
    ...paths('diff', '--no-renames', '--name-only', '-z', head, '--'),
    ...paths('ls-files', '--others', '--exclude-standard', '-z'),
  ]);
  for (const file of changed) {
    if (!tracked.has(file)) {
      needsFull = true;
      continue;
    }
    const tests = testCommand(file) ? [file] : relatedTests(file, tracked);
    if (tests.length === 0) needsFull = true;
    for (const test of tests) selected.add(test);
  }
  return { selected, needsFull, reason: needsFull ? 'unclassified_change' : 'no_selected_test', baseline };
}

function readHistory(file, tracked) {
  if (!file) return new Set();
  let lines;
  try {
    lines = readFileSync(file, 'utf8').split(/\r?\n/);
  } catch (error) {
    if (error.code === 'ENOENT') return new Set();
    throw error;
  }
  return new Set(lines.filter(test => tracked.has(test) && testCommand(test)));
}

function saveHistory(file, history) {
  if (!file) return;
  const temporary = `${file}.${process.pid}.tmp`;
  const lines = [...history].join('\n');
  writeFileSync(temporary, lines.length ? `${lines}\n` : '', { mode: 0o600, flag: 'wx' });
  try {
    renameSync(temporary, file);
  } finally {
    rmSync(temporary, { force: true });
  }
}

async function runTest(file, command, remaining, markFailed) {
  const started = performance.now();
  const { cwd, args } = command;
  const reproduce = { cwd, argv: ['bash', cwd === '.' ? 'tool/pinned.sh' : '../../tool/pinned.sh', ...args] };
  const child = spawn('bash', [pinned, ...args], {
    cwd: path.join(root, cwd), detached: true, stdio: ['ignore', 'pipe', 'ignore'],
  });
  const exited = new Promise(resolve => {
    child.once('error', () => resolve({ code: null }));
    child.once('close', (code, signal) => resolve({ code, signal }));
  });
  let interrupted;
  function forward(signal) {
    interrupted = signal;
    if (!child.pid) return;
    try {
      process.kill(-child.pid, signal);
    } catch (error) {
      if (error.code !== 'ESRCH') throw error;
    }
  }
  const elapsedMs = () => Math.round(performance.now() - started);
  process.on('SIGINT', forward);
  process.on('SIGTERM', forward);
  let firstFailure = false;
  let completed = false;
  let passed = 0;
  let skipped = 0;
  const linesById = new Map();
  try {
    for await (const line of createInterface({ input: child.stdout, crlfDelay: Infinity })) {
      let result;
      try {
        result = JSON.parse(line);
      } catch {
        continue;
      }
      if (!result || typeof result !== 'object') continue;
      if (result.type === 'done') completed = result.success === true;
      if (result.type === 'testStart' && Number.isInteger(result.test?.line) && Number.isInteger(result.test.id)) {
        linesById.set(result.test.id, result.test.line);
      }
      if (result.type === 'testDone' && result.hidden === false) {
        if (result.skipped === true) skipped++;
        else if (result.skipped === false && result.result === 'success') passed++;
      }
      const failed = result.type === 'error' || (result.type === 'testDone' && ['error', 'failure'].includes(result.result));
      if (failed && !firstFailure) {
        const testId = Number.isInteger(result.testID) ? result.testID : undefined;
        emit('test_failed', {
          file, testId, line: linesById.get(testId), at: new Date().toISOString(), elapsedMs: elapsedMs(), remaining, reproduce,
        });
        markFailed();
        firstFailure = true;
      }
    }
    const { code, signal } = await exited;
    interrupted ??= signal;
    let reason;
    if (interrupted) reason = 'interrupted';
    else if (firstFailure) reason = 'test_failure';
    else if (code !== 0) reason = 'sdk_exit';
    else if (!completed) reason = 'incomplete_report';
    else if (skipped > 0) reason = 'skipped_tests';
    else if (passed === 0) reason = 'no_test_passed';
    const status = reason ? 'failed' : 'passed';
    emit('test_result', {
      file, status, reason, code, signal: interrupted, at: new Date().toISOString(), elapsedMs: elapsedMs(),
      passed, skipped, completed, remaining, reproduce,
    });
    return { passed: !reason, interrupted };
  } catch (error) {
    forward('SIGTERM');
    await exited;
    throw error;
  } finally {
    process.off('SIGINT', forward);
    process.off('SIGTERM', forward);
  }
}

async function main() {
  const options = parseArgs(process.argv.slice(2));
  if (!options) {
    emit('usage', { argv: 'node tool/remote/focus.mjs [--base <commit>] [--failed-file <absolute-path>]' });
    return 64;
  }
  const head = git('rev-parse', 'HEAD').trim();
  const tracked = new Set(paths('ls-tree', '-r', '--name-only', '-z', head));
  const failedFile = options['--failed-file'];
  let history = readHistory(failedFile, tracked);
  const plan = loadPlan(options['--base'], head, tracked, history);
  const files = [...plan.selected];
  emit('focus_plan', { head, base: plan.baseline, files, required });
  if (plan.needsFull || files.length === 0) emit('full_required', { reason: plan.reason, required });
  let success = true;
  for (const [index, file] of files.entries()) {
    const { passed, interrupted } = await runTest(file, testCommand(file), files.length - index - 1, () => {
      history = new Set([file, ...history]);
      saveHistory(failedFile, history);
    });
    if (passed && history.delete(file)) saveHistory(failedFile, history);
    if (!passed) success = false;
    if (interrupted) break;
  }
  const exit = success ? (plan.needsFull || files.length === 0 ? 2 : 0) : 1;
  emit('focus_result', { status: { 0: 'focused_passed', 1: 'focused_failed', 2: 'full_required' }[exit], required });
  return exit;
}

try {
  process.exitCode = await main();
} catch {
  emit('focus_error', { required });
  process.exitCode = 1;
}
