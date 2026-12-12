import { test, expect } from '../fixtures';
import { pair, writeEvidence } from '../flows';

test('DEMO-PREFIX 실제 코어 시나리오 공통 설치·등록·거래방 조작 전반부', async ({ session, profile }) => {
  test.skip(process.env.E2E_DEMO_PREFIX !== '1' || session.core !== 'demo', '별도 조작기 검증: E2E_DEMO_PREFIX=1로 선택 실행');
  const { a, b } = await pair(profile, false);
  expect(await a.contactCount()).toBeGreaterThan(0);
  expect(await b.contactCount()).toBeGreaterThan(0);
  const storage = await a.storageCounts();
  expect(Object.keys(storage.databases).length).toBeGreaterThan(0);
  await a.openRoom('B');
  await a.chat('PREFIX-001', false);
  await a.chat('PREFIX-002', false);
  await expect.poll(() => a.conversation('PREFIX')).toEqual(['PREFIX-001', 'PREFIX-002']);
  await a.evidence('공통전반부');
  await writeEvidence('demo-prefix', { verified: ['install', 'code-copy-paste', 'contact-count', 'open-room', 'chat-order-from-screen', 'storage-counts'], storage, remoteCommunicationVerified: false });
});
