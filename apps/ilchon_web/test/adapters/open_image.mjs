// VM integration fixture. The caller supplies a disposable copy of the decoded image.
import { execFileSync } from 'node:child_process';
import { readFileSync } from 'node:fs';
import { join } from 'node:path';
import { DatabaseSync } from 'node:sqlite';
import { pathToFileURL } from 'node:url';

const [file, fault] = process.argv.slice(2);
const dist = process.env.MDK_FACADE_DIST;
const { BrowserSession, initSync } = await import(pathToFileURL(join(dist, 'ilchon_mdk_wasm.js')));
initSync({ module: readFileSync(join(dist, 'ilchon_mdk_wasm_bg.wasm')) });
globalThis.self = globalThis;
const account = JSON.parse(execFileSync(process.env.MDK_TEST_SIGNER, {
  input: JSON.stringify({ actor: 'B', operation: 'public' }),
}));
if (fault === 'cleanup') {
  const db = new DatabaseSync(file);
  try {
    db.exec("CREATE TRIGGER fail_cleanup BEFORE DELETE ON pending_application_events BEGIN SELECT RAISE(ABORT, 'write failed'); END;");
  } finally {
    db.close();
  }
}
try {
  const session = await BrowserSession.open(JSON.stringify({
    account: fault === 'unknown' ? '00' : account,
    slot: 'ab'.repeat(32),
    origin_relays: ['wss://relay.example'],
    image: readFileSync(file).toString('base64'),
    reclaim_on_image_limit: true,
  }), () => { throw new Error('unexpected host call'); });
  session.free();
  console.log('opened');
} catch (reason) {
  if (typeof reason !== 'string') throw reason;
  console.log(reason);
}
