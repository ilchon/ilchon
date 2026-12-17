import { createHash } from 'node:crypto';
import { mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const defaultLock = fileURLToPath(new URL('../../mdk/facade.lock', import.meta.url));
const files = { js: 'ilchon_mdk_wasm.js', wasm: 'ilchon_mdk_wasm_bg.wasm' };
const variants = {
  release: ['browser-session'],
  conformance: ['browser-session', 'conformance'],
};
const api = '1.1';
const stateFormat = 1;
const commitPattern = /^[0-9a-f]{40}$/;
const hashPattern = /^[0-9a-f]{64}$/;
const sha256 = bytes => createHash('sha256').update(bytes).digest('hex');

function require(condition, message) {
  if (!condition) throw new Error(message);
}

function readLock(file) {
  const pin = JSON.parse(readFileSync(file));
  require(pin.facade_api === api && pin.state_format === stateFormat, 'unsupported facade.lock API or state format');
  require(pin.release_tag === null && pin.url === null, 'facade.lock must describe a local candidate');
  require(commitPattern.test(pin.source_commit) && commitPattern.test(pin.mdk_commit), 'invalid facade.lock source commits');
  require(Number.isSafeInteger(pin.wasm_bytes_max) && pin.wasm_bytes_max > 0, 'invalid facade.lock Wasm size limit');
  for (const entry of [pin, pin.conformance]) {
    require(
      entry && ['info_sha256', 'wasm_sha256', 'js_sha256'].every(key => hashPattern.test(entry[key])),
      'invalid facade.lock artifact SHA-256',
    );
  }
  return pin;
}

function readCandidate(dist, variant, source, infoHash) {
  const folder = join(dist, variant);
  const manifest = readFileSync(join(folder, 'info.json'));
  require(sha256(manifest) === infoHash, `${variant}/info.json does not match the expected SHA-256`);
  const info = JSON.parse(manifest);
  require(
    info.facade_api === api &&
      info.state_format === stateFormat &&
      JSON.stringify(info.features) === JSON.stringify(variants[variant]) &&
      info.source_commit === source.source_commit &&
      info.mdk_commit === source.mdk_commit,
    `${variant}/info.json API, state format, features or source commits do not match`,
  );
  const assets = Object.entries(files).map(([kind, file]) => {
    const bytes = readFileSync(join(folder, file));
    const hash = sha256(bytes);
    require(
      bytes.length > 0 && bytes.length === info[`${kind}_bytes`] && hash === info[`${kind}_sha256`],
      `${variant}/${file} does not match info.json size and SHA-256`,
    );
    return { kind, file, bytes, hash };
  });
  return { infoHash, assets };
}

function verifyVariant(dist, variant, pin) {
  const expected = variant === 'release' ? pin : pin.conformance;
  const { assets } = readCandidate(dist, variant, pin, expected.info_sha256);
  for (const { kind, file, bytes, hash } of assets) {
    require(hash === expected[`${kind}_sha256`], `${variant}/${file} does not match facade.lock SHA-256`);
    if (kind === 'wasm') require(bytes.length <= pin.wasm_bytes_max, `${variant}/${file} exceeds facade.lock Wasm size limit`);
  }
  return assets;
}

function lockLocal(dist, lockFile, sourceCommit, mdkCommit, releaseInfo, conformanceInfo) {
  require(commitPattern.test(sourceCommit) && commitPattern.test(mdkCommit), 'expected full facade and MDK commit hashes');
  require(hashPattern.test(releaseInfo) && hashPattern.test(conformanceInfo), 'expected both trusted info.json SHA-256 values');
  const source = { source_commit: sourceCommit, mdk_commit: mdkCommit };
  const release = readCandidate(dist, 'release', source, releaseInfo);
  const conformance = readCandidate(dist, 'conformance', source, conformanceInfo);
  const hashes = ({ infoHash, assets }) => ({
    info_sha256: infoHash,
    ...Object.fromEntries(assets.map(({ kind, hash }) => [`${kind}_sha256`, hash])),
  });
  const pin = {
    facade_api: api,
    state_format: stateFormat,
    release_tag: null,
    url: null,
    ...source,
    ...hashes(release),
    wasm_bytes_max: Math.max(...[...release.assets, ...conformance.assets].filter(asset => asset.kind === 'wasm').map(asset => asset.bytes.length)),
    conformance: hashes(conformance),
  };
  mkdirSync(dirname(lockFile), { recursive: true });
  writeFileSync(lockFile, `${JSON.stringify(pin, null, 2)}\n`, { flag: 'wx' });
}

async function stage(dist, lockFile, variant, target, names) {
  require(Object.hasOwn(variants, variant) && target && ['hashed', 'plain'].includes(names), 'expected a variant, destination and names mode');
  const assets = verifyVariant(dist, variant, readLock(lockFile));
  mkdirSync(target, { recursive: true });
  const written = assets.map(({ kind, file, bytes, hash }) => {
    const name = names === 'hashed' ? `${file.slice(0, -(kind.length + 1))}.${hash.slice(0, 8)}.${kind}` : file;
    writeFileSync(join(target, name), bytes);
    return name;
  });
  const { BrowserSession } = await import(pathToFileURL(resolve(target, written[0])));
  require(typeof BrowserSession?.apiVersion === 'function', 'MDK distribution must export BrowserSession.apiVersion');
  console.log(written.join(' '));
}

async function main() {
  const [command, dist = process.env.MDK_FACADE_DIST, lockFile = defaultLock, ...args] = process.argv.slice(2);
  require(dist, 'set MDK_FACADE_DIST to the verified local dist directory');
  switch (command) {
    case 'compare-rebuild': {
      require(args.length === 0, 'usage: compare-rebuild [dist] [lock]');
      const pin = readLock(lockFile);
      const digest = sha256(readFileSync(join(dist, 'release', 'info.json')));
      const { assets } = readCandidate(dist, 'release', pin, digest);
      const wasm = assets.find(asset => asset.kind === 'wasm');
      require(wasm.bytes.length <= pin.wasm_bytes_max, 'rebuilt Wasm exceeds facade.lock size limit');
      const same = digest === pin.info_sha256 && assets.every(({ kind, hash }) => pin[kind + '_sha256'] === hash);
      console.log(same ? 'identical' : 'different');
      break;
    }
    case 'verify-release':
    case 'verify': {
      require(args.length === 0, 'usage: verify[-release] [dist] [lock]');
      const pin = readLock(lockFile);
      const selected = command === 'verify-release' ? ['release'] : Object.keys(variants);
      for (const variant of selected) verifyVariant(dist, variant, pin);
      console.log(`facade.lock verified: ${pin.source_commit}`);
      break;
    }
    case 'stage':
      require(args.length === 3, 'usage: stage <dist> <lock> <variant> <destination> <hashed|plain>');
      await stage(dist, lockFile, ...args);
      break;
    case 'lock-local':
      require(args.length === 4, 'usage: lock-local <dist> <lock> <facade commit> <MDK commit> <release info SHA> <conformance info SHA>');
      lockLocal(dist, lockFile, ...args);
      break;
    default:
      throw new Error('expected verify, verify-release, stage or lock-local');
  }
}

main().catch(error => {
  console.error(`facade pin: ${error.message}`);
  process.exitCode = 1;
});
