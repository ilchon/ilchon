import { defineConfig } from '@playwright/test';
import type { ReporterDescription } from '@playwright/test';
import path from 'node:path';
import { homedir } from 'node:os';

process.env.E2E_RUN_ID ??= `${new Date().toISOString().replace(/[:.]/g, '-')}-${process.pid}`;
const evidence = process.env.E2E_SESSION ? path.dirname(process.env.E2E_SESSION) : path.join(process.env.E2E_EVIDENCE_ROOT ?? path.join(homedir(), 'e2e-evidence'), process.env.E2E_RUN_ID);
const webkit = process.env.E2E_BROWSER === 'webkit';
const reporters: ReporterDescription[] = [['list'], ['./reporter.ts', { evidence }]];
if (process.env.E2E_BLOB_FILE) reporters.push(['blob', { outputFile: process.env.E2E_BLOB_FILE }]);
export default defineConfig({
  testDir: './scenarios',
  globalSetup: './setup.ts',
  outputDir: path.join(evidence, 'playwright'),
  reporter: reporters,
  workers: 1,
  fullyParallel: false,
  retries: 0,
  timeout: 90_000,
  expect: { timeout: 15_000 },
  use: {
    browserName: webkit ? 'webkit' : 'chromium',
    headless: true,
    actionTimeout: 15_000,
    viewport: { width: 390, height: 844 },
    locale: 'ko-KR',
    launchOptions: webkit ? {} : { executablePath: process.env.E2E_CHROME, args: ['--no-sandbox', '--disable-gpu'] },
    trace: 'off',
  },
});
