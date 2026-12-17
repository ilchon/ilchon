import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { createHash } from 'node:crypto';
import { existsSync, mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import test from 'node:test';
import { fileURLToPath } from 'node:url';

const cli = fileURLToPath(new URL('facade_pin.mjs', import.meta.url));
const sourceCommit = 'a'.repeat(40);
const mdkCommit = 'b'.repeat(40);
const sha256 = value => createHash('sha256').update(value).digest('hex');

function fixture(t) {
  const root = mkdtempSync(join(tmpdir(), 'facade-pin-'));
  t.after(() => rmSync(root, { recursive: true, force: true }));
  const dist = join(root, 'dist');
  const lock = join(root, 'facade.lock');
  const commands = (command, ...args) => spawnSync(process.execPath, [cli, command, dist, lock, ...args], { encoding: 'utf8' });
  const hashes = ['release', 'conformance'].map(variant => {
    const folder = join(dist, variant);
    mkdirSync(folder, { recursive: true });
    const features = variant === 'release' ? ['browser-session'] : ['browser-session', 'conformance'];
    const js = Buffer.from('export class BrowserSession { static apiVersion() { return 1; } }\n');
    const wasm = Buffer.from([0, 97, 115, 109, variant.length]);
    const info = JSON.stringify({
      facade_api: '1.1',
      state_format: 1,
      source_commit: sourceCommit,
      mdk_commit: mdkCommit,
      features,
      js_bytes: js.length,
      js_sha256: sha256(js),
      wasm_bytes: wasm.length,
      wasm_sha256: sha256(wasm),
    });
    writeFileSync(join(folder, 'info.json'), info);
    writeFileSync(join(folder, 'ilchon_mdk_wasm.js'), js);
    writeFileSync(join(folder, 'ilchon_mdk_wasm_bg.wasm'), wasm);
    return sha256(info);
  });
  const generated = commands('lock-local', sourceCommit, mdkCommit, ...hashes);
  assert.equal(generated.status, 0, generated.stderr);
  return { root, dist, lock, commands, hashes };
}

test('FP-1 refuses an altered Wasm file at verification and staging', t => {
  const { root, dist, commands } = fixture(t);
  const wasmPath = join(dist, 'release/ilchon_mdk_wasm_bg.wasm');
  const wasm = readFileSync(wasmPath);
  wasm[wasm.length - 1] ^= 1;
  writeFileSync(wasmPath, wasm);
  const verified = commands('verify');
  assert.equal(verified.status, 1);
  assert.match(verified.stderr, /wasm does not match info.json size and SHA-256/);
  const staged = commands('stage', 'release', join(root, 'web'), 'hashed');
  assert.equal(staged.status, 1);
  assert.equal(existsSync(join(root, 'web')), false);
});

test('release builds verify the pinned engine without requiring the test distribution', t => {
  const { dist, commands } = fixture(t);
  rmSync(join(dist, 'conformance'), { recursive: true });
  assert.equal(commands('verify-release').status, 0);
  assert.equal(commands('verify').status, 1);
  writeFileSync(join(dist, 'release/ilchon_mdk_wasm.js'), 'export class Facade {}');
  assert.equal(commands('verify-release').status, 1);
});

test('FP-2 refuses the correct files against an altered Wasm lock hash', t => {
  const { commands, lock } = fixture(t);
  const pin = JSON.parse(readFileSync(lock));
  pin.wasm_sha256 = '1'.repeat(64);
  writeFileSync(lock, JSON.stringify(pin));
  const result = commands('verify');
  assert.equal(result.status, 1);
  assert.match(result.stderr, /wasm does not match facade.lock SHA-256/);
});

test('FP-3 verifies the matching pair and stages the same bytes', t => {
  const { root, dist, commands } = fixture(t);
  const checked = commands('verify');
  assert.equal(checked.status, 0, checked.stderr);
  const output = join(root, 'web');
  const staged = commands('stage', 'release', output, 'hashed');
  assert.equal(staged.status, 0, staged.stderr);
  const [js, wasm] = staged.stdout.trim().split(' ');
  assert.match(wasm, /^ilchon_mdk_wasm_bg\.[a-f0-9]{8}\.wasm$/);
  assert.deepEqual(readFileSync(join(output, js)), readFileSync(join(dist, 'release/ilchon_mdk_wasm.js')));
  assert.deepEqual(readFileSync(join(output, wasm)), readFileSync(join(dist, 'release/ilchon_mdk_wasm_bg.wasm')));
});

test('the lock binds the conformance manifest and the Wasm size limit and resists replacement', t => {
  const { dist, lock, commands, hashes } = fixture(t);
  assert.equal(commands('lock-local', sourceCommit, mdkCommit, ...hashes).status, 1);
  const pin = JSON.parse(readFileSync(lock));
  assert.equal(pin.release_tag, null);
  assert.equal(pin.url, null);
  pin.wasm_bytes_max = 1;
  writeFileSync(lock, JSON.stringify(pin));
  assert.match(commands('verify').stderr, /exceeds facade.lock Wasm size limit/);

  pin.wasm_bytes_max = 5;
  writeFileSync(lock, JSON.stringify(pin));
  const manifestPath = join(dist, 'conformance/info.json');
  const manifest = JSON.parse(readFileSync(manifestPath));
  writeFileSync(manifestPath, JSON.stringify({ ...manifest, source_commit: 'c'.repeat(40) }));
  const result = commands('verify');
  assert.equal(result.status, 1);
  assert.match(result.stderr, /conformance\/info.json does not match the expected SHA-256/);
});

test('source rebuild checks still reject a malformed pin, a different revision and damaged bytes', t => {
  const { dist, lock, commands } = fixture(t);
  const pin = JSON.parse(readFileSync(lock));
  assert.equal(commands('compare-rebuild').stdout.trim(), 'identical');
  writeFileSync(lock, JSON.stringify({ ...pin, wasm_sha256: '0'.repeat(64) }));
  assert.equal(commands('compare-rebuild').stdout.trim(), 'different');
  assert.equal(commands('verify-release').status, 1);
  writeFileSync(lock, JSON.stringify({ ...pin, info_sha256: 'invalid' }));
  assert.equal(commands('compare-rebuild').status, 1);
  writeFileSync(lock, JSON.stringify({ ...pin, source_commit: 'c'.repeat(40) }));
  assert.equal(commands('compare-rebuild').status, 1);
  writeFileSync(lock, JSON.stringify(pin));
  writeFileSync(join(dist, 'release/ilchon_mdk_wasm.js'), 'damaged');
  assert.equal(commands('compare-rebuild').status, 1);
});
