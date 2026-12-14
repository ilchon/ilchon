import { test as base, expect } from '@playwright/test';
import { Profile } from './driver';
import { readSession } from './runtime.mjs';

export type Session = { baseURL: string; deviceAURL?: string; evidenceDir: string; core: 'demo' | 'real'; ports: Record<string, number>; relays: string[]; versions: Record<string, string> };
export const test = base.extend<{ session: Session; profile: (name: string, observe?: (url: string) => void) => Promise<Profile> }>({
  session: async ({}, use: (value: Session) => Promise<void>) => {
    const session: Session = await readSession();
    if (session.deviceAURL) {
      await Promise.all([session.deviceAURL, session.baseURL].map(async url => {
        const response = await fetch(`${url}/__e2e/build`, {
          method: 'POST',
          headers: { 'content-type': 'application/json' },
          body: JSON.stringify({ version: '1' }),
        });
        if (!response.ok) throw new Error(`Could not reset build selection at ${url}: HTTP ${response.status}`);
      }));
    }
    await use(session);
  },
  profile: async ({ browser, session }, use, info) => {
    const profiles: Profile[] = [];
    await use(async (name, observe) => {
      const url = name === 'A' ? session.deviceAURL ?? session.baseURL : session.baseURL;
      const profile = await Profile.open(browser, name, url, info.outputPath('steps'), info, session.relays, session.core, observe);
      profiles.push(profile);
      return profile;
    });
    try {
      for (const profile of profiles) {
        if (info.status !== info.expectedStatus && !profile.page.isClosed()) await profile.evidence('실패-failure').catch(() => {});
        expect(profile.errors, `${profile.name} runtime errors`).toEqual([]);
      }
    } finally { for (const profile of profiles) await profile.close(); }
  },
});
export { expect };
