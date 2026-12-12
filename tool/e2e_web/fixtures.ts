import { test as base, expect } from '@playwright/test';
import { Profile } from './driver';
import { readSession } from './runtime.mjs';

export type Session = { baseURL: string; evidenceDir: string; core: 'demo' | 'real'; ports: Record<string, number>; relays: string[]; versions: Record<string, string> };
export const test = base.extend<{ session: Session; profile: (name: string) => Promise<Profile> }>({
  session: async ({}, use: (value: Session) => Promise<void>) => { await use(await readSession()); },
  profile: async ({ browser, session }, use, info) => {
    const profiles: Profile[] = [];
    await use(async name => {
      const profile = await Profile.open(browser, name, session.baseURL, info.outputPath('steps'), info, session.relays, session.core);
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
