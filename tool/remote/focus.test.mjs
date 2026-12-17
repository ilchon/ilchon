import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { copyFileSync, mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import path from 'node:path';
import test from 'node:test';

const dart = 'packages/ilchon_core/test/leaf_test.dart';
const flutter = 'apps/ilchon_web/test/screen_test.dart';
const browser = 'apps/ilchon_web/test/test_realtime/browser_test.dart';
const source = 'packages/ilchon_core/lib/src/domain/leaf.dart';

function fixture(t) {
  const temporary = mkdtempSync(path.join(tmpdir(), 'ilchon-focus-test-'));
  t.after(() => rmSync(temporary, { recursive: true, force: true }));
  const cwd = path.join(temporary, 'repo');
  const failedFile = path.join(temporary, 'recent');
  function file(name, content) {
    const destination = path.join(cwd, name);
    mkdirSync(path.dirname(destination), { recursive: true });
    writeFileSync(destination, content);
  }
  function git(...args) {
    const result = spawnSync('git', args, { cwd, encoding: 'utf8' });
    assert.equal(result.status, 0, result.stderr);
  }
  function commit() {
    git('add', '.');
    git('-c', 'user.name=Test', '-c', 'user.email=test@example.invalid', '-c', 'commit.gpgsign=false',
      '-c', 'core.hooksPath=/dev/null', 'commit', '-qm', 'fixture');
  }
  function run(expected, options = [], mode = 'pass') {
    const result = spawnSync(process.execPath, ['tool/remote/focus.mjs', '--failed-file', failedFile, ...options], {
      cwd, encoding: 'utf8', timeout: 5000, env: { ...process.env, ILCHON_FOCUS_FIXTURE_RESULT: mode },
    });
    assert.equal(result.status, expected, result.stdout + result.stderr);
    assert.doesNotMatch(result.stdout + result.stderr, /hidden-detail/);
    return result.stdout.trim().split('\n').map(line => JSON.parse(line));
  }
  file('tool/remote/focus.mjs', '');
  copyFileSync(new URL('./focus.mjs', import.meta.url), path.join(cwd, 'tool/remote/focus.mjs'));
  file('tool/pinned.sh', `
printf 'hidden-detail on stderr\n' >&2
printf 'hidden-detail on stdout\n'
if [[ "$ILCHON_FOCUS_FIXTURE_RESULT" = 'fail' && "$*" = *leaf_test.dart ]]; then
  printf '%s\n' '{"type":"testStart","test":{"id":7,"line":12,"name":"hidden-detail"}}'
  printf '%s\n' '{"type":"error","testID":7,"error":"hidden-detail"}'
  printf '%s\n' '{"type":"done","success":false}'
  exit 1
fi
if [[ "$ILCHON_FOCUS_FIXTURE_RESULT" = 'incomplete' ]]; then
  printf '%s\n' '{"type":"testDone","result":"success","hidden":false,"skipped":false}'
  exit 0
fi
if [[ "$ILCHON_FOCUS_FIXTURE_RESULT" = 'skipped' ]]; then
  printf '%s\n' '{"type":"testDone","result":"success","hidden":false,"skipped":true}'
fi
printf '%s\n' '{"type":"testDone","result":"success","hidden":false,"skipped":false}'
printf '%s\n' '{"type":"done","success":true}'
`);
  file('packages/ilchon_core/pubspec.yaml', 'name: ilchon_core\n');
  file('apps/ilchon_web/pubspec.yaml', 'dependencies:\n  flutter:\n    sdk: flutter\n');
  file('pubspec.yaml', 'name: workspace\n');
  file(dart, "import 'package:ilchon_core/src/domain/leaf.dart';\n");
  file(source, 'const leaf = 1;\n');
  file(flutter, '// Flutter fixture\n');
  file(browser, '// Browser fixture\n');
  git('init', '-q');
  commit();
  return { file, failedFile, commit, run };
}

test('runs a direct Dart leaf test and a changed Flutter test using their respective pinned SDKs', t => {
  const { file, commit, run } = fixture(t);
  file(source, 'const leaf = 2;\n');
  commit();
  file(flutter, '// Changed without committing\n');
  const events = run(0);
  const results = events.filter(result => result.event === 'test_result');
  assert.deepEqual(results.map(result => result.file).sort(), [flutter, dart]);
  assert.equal(results.find(result => result.file === dart).reproduce.argv[2], 'dart');
  const flutterCommand = results.find(result => result.file === flutter).reproduce;
  assert.equal(flutterCommand.argv[2], 'flutter');
  assert.ok(flutterCommand.argv.includes('--no-pub'));
});

test('prioritizes recorded failures and emits safe reproduction data and progress', t => {
  const { file, failedFile, run } = fixture(t);
  file(flutter, '// Changed Flutter fixture\n');
  writeFileSync(failedFile, `${dart}\n../../hidden-detail_test.dart\n${browser}\n`);
  const events = run(1, ['--base', 'HEAD'], 'fail');
  assert.deepEqual(events[0].files, [dart, flutter]);
  const failure = events.find(result => result.event === 'test_failed');
  assert.equal(failure.file, dart);
  assert.equal(failure.testId, 7);
  assert.equal(failure.line, 12);
  assert.equal(failure.remaining, 1);
  assert.ok(Number.isFinite(Date.parse(failure.at)));
  assert.equal(readFileSync(failedFile, 'utf8'), `${dart}\n`);
  run(0, ['--base', 'HEAD']);
  assert.equal(readFileSync(failedFile, 'utf8'), '');
});

test('asks for the full checks for browser, workspace config, unmapped source or unknown base', t => {
  const { file, run } = fixture(t);
  file(browser, '// Changed browser fixture\n');
  file('pubspec.yaml', 'name: changed\n');
  file('packages/ilchon_core/lib/src/domain/unmapped.dart', 'const other = 1;\n');
  file(flutter, '// Changed Flutter fixture\n');
  const events = run(2, ['--base', 'HEAD']);
  assert.deepEqual(events[0].files, [flutter]);
  assert.equal(events[1].reason, 'unclassified_change');
  const missingBase = run(2, ['--base', 'missing-commit']);
  assert.equal(missingBase[1].reason, 'unknown_base');
  assert.deepEqual(missingBase[0].files, []);
});

test('requires an explicit completed result and treats skipped cases as incomplete', t => {
  const { file, failedFile, run } = fixture(t);
  file(dart, '// Changed Dart fixture\n');
  for (const [mode, reason] of [['incomplete', 'incomplete_report'], ['skipped', 'skipped_tests']]) {
    const events = run(1, ['--base', 'HEAD'], mode);
    const result = events.find(event => event.event === 'test_result');
    assert.equal(result.status, 'failed');
    assert.equal(result.reason, reason);
  }
  assert.throws(() => readFileSync(failedFile), { code: 'ENOENT' });
});
