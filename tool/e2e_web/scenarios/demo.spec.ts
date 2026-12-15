import { test, expect } from '../fixtures';
import { paymentAddress } from '../flows';

const pin = '583927';

test('DEMO-INSTALL 설치 → 12단어 확인 → PIN → 매물', async ({ profile }) => {
  const a = await profile('install');
  await a.install(pin);
  const board = a.button('매물');
  await expect(board).toBeVisible();
  await expect(board).toHaveAttribute('aria-current', 'true');
});

test('DEMO-PROFILES 두 프로필 저장소 분리와 등록 텍스트 경로', async ({ profile }) => {
  const a = await profile('A');
  const b = await profile('B');
  await a.install(pin);
  await expect(b.button(/^새로 시작하기/)).toBeVisible();
  await b.evidence('A설치후에도B는빈프로필');
  await b.install('746291');
  await a.openConnect();
  const codeA = await a.copyCode();
  await b.openConnect();
  const codeB = await b.copyCode();
  await Promise.all([a.pasteCode(codeB, '화면시험 B'), b.pasteCode(codeA, '화면시험 A')]);
  await Promise.all([a.openContacts(), b.openContacts()]);
  await expect(a.contact('화면시험 B')).toBeVisible();
  await expect(b.contact('화면시험 A')).toBeVisible();
  await a.reload();
  await a.unlock(pin);
  await b.reload();
  await b.beginUnlock(pin);
  await expect(b.page.locator('flt-semantics-host').getByText('PIN이 맞지 않아요', { exact: true })).toBeVisible();
  await b.unlock('746291');
});

test('DEMO-TRADE 한 프로필 대상 선택 → 매물 → 받은 매물 → 대화 → 완료', async ({ session, profile }) => {
  test.skip(session.core !== 'demo', '데모에 준비된 일촌·매물을 사용');
  const a = await profile('trade');
  await a.install(pin);
  await a.selectAudience('김민준', false);
  await a.selectAudience('김민준', true);
  await a.postOffer('120000', '구매');
  await expect(a.page.getByRole('group', {
    name: /^내 매물(?: 일촌 \d+명에게 보내는 중이에요| 고른 일촌에게 모두 보냈어요)? ₩120,000 구매 · 원화 · /,
  })).toBeVisible();
  await a.openReceived('김민준');
  await a.chat('화면 시험 대화 한 줄');
  await a.openReceive();
  await a.page.goBack();
  await expect(a.field('비트코인 받을 곳')).toHaveCount(0);
  await a.settleNavigation();
  await a.complete('10000');
});

test('DEMO-TRADE-REOPEN 다시 열린 받을 곳 시트에서 새 주소 입력', async ({ session, profile }) => {
  test.skip(session.core !== 'demo', '데모에 준비된 일촌·매물을 사용');
  const a = await profile('trade');
  await a.install();
  await a.openReceived('김민준');
  await a.chat('받을 곳 확인');
  for (const tag of ['R6c-first', 'R6c-second']) {
    await a.openReceive();
    await a.input('받을 금액', '10000');
    await a.input('비트코인 받을 곳', paymentAddress(tag));
    await a.page.goBack();
    await expect(a.field('비트코인 받을 곳')).toHaveCount(0);
  }
});

test('FAULT-RESTART 새로 고침과 탭 강제 종료 후 같은 프로필 PIN 유지', async ({ profile }) => {
  const a = await profile('restart');
  await a.install(pin);
  await a.reload();
  await a.unlock(pin);
  await a.crashAndReopen();
  await a.unlock(pin);
});

test('DEMO-RESTORE 초기화 → 12단어 복구 → 새 PIN 유지', async ({ profile }) => {
  const a = await profile('restore');
  const words = await a.install(pin);
  await a.reload();
  await a.resetFromLock();
  await a.restore(words, '746291');
  await a.reload();
  await a.unlock('746291');
});

test('FAULT-TABS 같은 프로필 두 탭 잠금', async ({ profile }) => {
  const a = await profile('single-tab');
  await a.install(pin);
  const first = a.page;
  await a.openTab();
  await a.evidence('두번째탭');
  await expect(a.page.getByRole('heading', { name: /다른.*(탭|창)|한.*탭/ })).toBeVisible();
  await expect(a.button('1')).toBeHidden();
  await first.close();
  await a.reload();
  await a.unlock(pin);
});
