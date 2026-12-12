import { defineConfig } from '@playwright/test';
import path from 'node:path';
import base from '../../../../tool/e2e_web/playwright.config';

export default defineConfig({
  ...base,
  testDir: '.',
  testMatch: 'profile_lock_browser.spec.ts',
  globalSetup: path.resolve('tool/e2e_web/setup.ts'),
  reporter: [['list']],
});
