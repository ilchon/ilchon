import fs from 'node:fs/promises';
import { assertReleaseBuilds, launch, readSession } from './runtime.mjs';
import { launchOptions } from './launch.mjs';

export default async function setup() {
  if (process.env.E2E_SESSION) {
    const session = await readSession();
    const response = await fetch(`${session.baseURL}/__e2e/session`);
    const live = await response.json();
    if (!response.ok || live.runId !== session.runId) throw new Error('Session is unavailable or belongs to another run');
    if (live.core === 'real' && process.env.E2E_MDK_CONFORMANCE !== '1') {
      await assertReleaseBuilds(Object.values(live.versions));
    }
    return;
  }
  const run = await launch(launchOptions());
  process.env.E2E_SESSION = `${run.evidenceDir}/session.json`;
  process.stdout.write(`evidence: ${run.evidenceDir}\n`);
  await fs.writeFile(`${run.evidenceDir}/invocation.json`, JSON.stringify({ command: 'npx playwright test -c tool/e2e_web/playwright.config.ts', argv: process.argv }, null, 2));
  return () => run.close();
}
