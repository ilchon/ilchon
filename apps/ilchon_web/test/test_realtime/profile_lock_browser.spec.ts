import { expect } from '@playwright/test';
import { test } from '../../../../tool/e2e_web/fixtures';
import { enableSemantics } from '../../../../tool/e2e_web/driver';

for (const trigger of ['pageshow', 'visibilitychange', 'missing-held'] as const) {
  test(`R-BFC ${trigger} reloads the document after profile lock loss`, async ({ browser, session }) => {
    const context = await browser.newContext({ viewport: { width: 390, height: 844 }, locale: 'ko-KR' });
    try {
      await context.addInitScript(() => {
        sessionStorage.setItem('u7a-boots', String(Number(sessionStorage.getItem('u7a-boots') ?? 0) + 1));
        const request = navigator.locks.request.bind(navigator.locks);
        const query = navigator.locks.query.bind(navigator.locks);
        let lose: () => void;
        let missing = false;
        Object.defineProperty(navigator.locks, 'request', {
          value: (name: string, options: LockOptions, callback: LockGrantedCallback<unknown>) => {
            const pending = request(name, options, callback);
            if (name !== 'ilchon-profile:default') return pending;
            return Promise.race([pending, new Promise((_, reject) => {
              lose = () => reject(new DOMException('suspended', 'AbortError'));
            })]);
          },
        });
        Object.defineProperty(navigator.locks, 'query', {
          value: async () => {
            const snapshot = await query();
            return missing ? { ...snapshot, held: snapshot.held?.filter(lock => lock.name !== 'ilchon-profile:default') } : snapshot;
          },
        });
        Object.assign(window, {
          u7aLose: () => lose(),
          u7aMissing: () => { missing = true; },
        });
      });
      const page = await context.newPage();
      const errors: string[] = [];
      page.on('pageerror', error => errors.push(error.message));
      await page.goto(session.baseURL);
      await enableSemantics(page);
      await expect(page.getByRole('button', { name: /^새로 시작하기/ })).toBeVisible();
      await expect(page).toHaveTitle('일촌');
      await Promise.all([
        page.waitForNavigation({ waitUntil: 'domcontentloaded' }),
        page.evaluate(async mode => {
          const hooks = window as unknown as { u7aLose(): void; u7aMissing(): void };
          if (mode === 'missing-held') hooks.u7aMissing();
          else hooks.u7aLose();
          await new Promise(resolve => setTimeout(resolve, 50));
          if (mode === 'visibilitychange') document.dispatchEvent(new Event('visibilitychange'));
          else window.dispatchEvent(new PageTransitionEvent('pageshow', { persisted: true }));
        }, trigger),
      ]);
      await enableSemantics(page);
      await expect(page.getByRole('button', { name: /^새로 시작하기/ })).toBeVisible();
      expect(await page.evaluate(() => sessionStorage.getItem('u7a-boots'))).toBe('2');
      expect(await page.evaluate(() => performance.getEntriesByType('navigation').map(entry => (entry as PerformanceNavigationTiming).type))).toEqual(['reload']);
      expect(errors).toEqual([]);
      await page.screenshot({ path: `${session.evidenceDir}/u7a-${trigger}.png` });
    } finally {
      await context.close();
    }
  });
}
