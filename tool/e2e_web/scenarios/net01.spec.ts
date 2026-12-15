import { expect, test } from '../fixtures';
import { pair, pins, realOnly, round, writeEvidence } from '../flows';
import { allowedOrigins, classifyOutboundUrl } from '../net01_allowlist';

test('NET-01 허용 목록 밖 외부 통신 0건', async ({ session, profile }) => {
  realOnly(session, 'NET-01');
  test.setTimeout(180_000);
  const allow = allowedOrigins(session.baseURL, session.relays);
  const counts = { 'same-origin': 0, 'session-relay': 0, 'list-relay': 0, 'rate-feed': 0, 'local-scheme': 0 };
  const violations: string[] = [];
  function record(url: string) {
    const kind = classifyOutboundUrl(url, allow);
    if (kind === 'violation') violations.push(new URL(url).origin);
    else counts[kind]++;
  }

  const { a, b } = await pair(name => profile(name, record));
  await round(a, b, '똠 쌰 펲 こんにちは 🧡');
  await a.reload();
  await a.unlock(pins.A);
  await a.board();
  await a.button('앱 설정').click();
  await expect(a.page.getByRole('heading', { name: '앱 설정', exact: true })).toBeVisible();
  await a.page.waitForTimeout(450);
  const legal = a.button('이용 안내 및 개인정보');
  await a.page.mouse.move(190, 600);
  await a.page.mouse.wheel(0, 800);
  await expect(legal).toBeAttached();
  await expect(legal).toBeInViewport({ ratio: 1 });
  await legal.click();
  await expect(a.text(/거래와 책임 안내/)).toBeVisible();

  await writeEvidence('NET-01', { counts, violations, violationCount: violations.length });
  expect(violations).toEqual([]);
  expect(counts['same-origin']).toBeGreaterThan(0);
  expect(counts['session-relay']).toBeGreaterThan(0);
});
