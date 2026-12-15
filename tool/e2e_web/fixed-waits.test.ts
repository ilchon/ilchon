import assert from 'node:assert/strict';
import { readdir, readFile } from 'node:fs/promises';
import path from 'node:path';
import test from 'node:test';
import { fileURLToPath } from 'node:url';

// Fixed-time waits hide the real condition and slow every run. They belong only inside these Profile helpers.
const allowedFixedWaitHelpers: ReadonlyMap<string, string> = new Map([
  ['driver.ts', 'settleNavigation|observeQuietly'],
]);

async function listTypeScriptFiles(directory: string): Promise<string[]> {
  const found: string[] = [];
  for (const entry of await readdir(directory, { withFileTypes: true })) {
    const full = path.join(directory, entry.name);
    if (entry.isDirectory()) {
      if (entry.name !== 'node_modules') found.push(...await listTypeScriptFiles(full));
    } else if (entry.name.endsWith('.ts')) found.push(full);
  }
  return found;
}

test('fixed-time waits exist only inside the driver helpers', async () => {
  const root = path.dirname(fileURLToPath(import.meta.url));
  const violations: string[] = [];
  for (const file of await listTypeScriptFiles(root)) {
    const lines = (await readFile(file, 'utf8')).split('\n');
    const relative = path.relative(path.resolve(root, '../..'), file);
    const allowed = new RegExp(`^(${allowedFixedWaitHelpers.get(path.relative(root, file)) ?? '(?!)'})$`);
    lines.forEach((line, index) => {
      if (!/\.waitForTimeout\s*\(/.test(line) || line.trim().startsWith('//')) return;
      let owner = '';
      for (let i = index; i >= 0; i--) {
        const method = /^ {2}(?:async\s+)?(\w+)\s*\(/.exec(lines[i]);
        if (method) { owner = method[1]; break; }
      }
      if (!allowed.test(owner)) {
        violations.push(`${relative}:${index + 1}: fixed-time wait. Wait for a visible condition with expect(...), or call profile.settleNavigation() (push lock) / profile.observeQuietly(ms) (negative check) from driver.ts.`);
      }
    });
  }
  assert.deepEqual(violations, []);
});
