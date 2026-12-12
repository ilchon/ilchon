import { test, expect } from '../fixtures';
import { control, dialogue, done, openTrade, pair, realOnly, relayEvents, writeEvidence } from '../flows';

test.describe.configure({ timeout: 240_000 });

test('FAULT-RELAY 중계 끊김·재시작 뒤 정확히 한 번 수신', async ({ session, profile }) => {
  realOnly(session, '모든 중계 down → A의 연결 수 0 → 글 전송 실패 → 같은 포트 up → 양쪽 재연결 뒤 B에 0줄 → 다시 보내기 → B에 1줄·A 전송 표시 해제 → 대화·완료·중계 사건 증가.');
  const { a, b } = await pair(profile);
  await openTrade(a, b);
  const before = await relayEvents(session);
  const message = 'FAULT-RELAY 복귀할 글';
  try {
    await a.waitForOpenRelays(true);
    for (const peer of [a, b]) peer.allowRelayRefusals(session.relays);
    await control(session, 'down');
    await a.waitForOpenRelays(false);
    await a.evidence('중계연결0');
    await a.openRoom('B');
    await a.chat(message);
    const retry = a.failedChat(message);
    await expect(retry).toBeVisible();
    await a.evidence('전송실패');
    await control(session, 'up');
    await Promise.all([a.waitForOpenRelays(true), b.waitForOpenRelays(true)]);
    for (const peer of [a, b]) peer.allowRelayRefusals([]);
    await Promise.all([a.openRoom('B'), b.openRoom('A')]);
    await expect(retry).toBeVisible();
    const received = b.text(message);
    await expect(received).toHaveCount(0);
    await b.evidence('재연결후다시보내기전');

    await retry.click();
    await expect(received).toHaveCount(1);
    await expect(a.sendingChat()).toBeHidden();
    await expect(retry).toBeHidden();
    await expect(a.text(message)).toBeVisible();
    await a.evidence('다시보내기완료');
    await b.evidence('다시보내기수신');
    await dialogue(a, b, 'FAULT-RELAY');
    await done(a, b);
    const after = await relayEvents(session);
    expect(Object.entries(after).some(([name, relay]) => relay.events!.length > before[name].events!.length)).toBe(true);
    await writeEvidence('FAULT-RELAY', { before, after });
  } finally { await control(session, 'up'); await control(session, 'reset'); }
});

test('FAULT-RELAY-HANDED 넘긴 글은 중계 재시작 뒤 자동으로 한 번 수신', async ({ session, profile }) => {
  realOnly(session, 'silent에서 A의 글 보내는 중과 실제 발행 확인 → B에 0줄 → down·up → 재전송 조작 없이 B에 1줄·A 전송 표시 해제.');
  const { a, b } = await pair(profile);
  await openTrade(a, b);
  const message = 'FAULT-RELAY-HANDED 이미 넘긴 글';
  try {
    await control(session, 'silent');
    const offset = a.wire.published.length;
    await a.chat(message, false);
    await expect(a.sendingChat()).toBeVisible();
    const emitted = () => a.wire.published.slice(offset).filter(event => event.kind === 445).map(event => event.id);
    await expect.poll(() => emitted().length, { message: 'silent 중 실제 그룹 EVENT 발행' }).toBeGreaterThan(0);
    const handedIds = [...new Set(emitted())];
    const received = b.text(message);
    await expect(received).toHaveCount(0);
    await a.evidence('넘긴글보내는중');
    for (const peer of [a, b]) peer.allowRelayRefusals(session.relays);
    await control(session, 'down');
    await control(session, 'reset');
    await control(session, 'up');

    await expect(received).toHaveCount(1, { timeout: 90_000 });
    await expect(a.sendingChat()).toBeHidden();
    await expect(a.failedChat(message)).toBeHidden();
    await expect(a.text(message)).toBeVisible();
    for (const peer of [a, b]) peer.allowRelayRefusals([]);
    const receivedIds = handedIds.filter(id => b.wire.received.some(event => event.id === id));
    expect(receivedIds).toHaveLength(1);
    await b.evidence('넘긴글자동수신');
    await writeEvidence('FAULT-RELAY-HANDED', { handedIds, receivedIds, relays: await relayEvents(session) });
  } finally { await control(session, 'reset'); await control(session, 'up'); }
});

test('FAULT-SLOW 느린 응답 중 진행 상태와 중복 제출 방지', async ({ session, profile }) => {
  realOnly(session, 'control delay 3000 → 매물 보내는 중 → 상대 한 건 → 대화 로컬 기록·상대 한 줄 → reset → 양방향 대화·완료 일치.');
  const { a, b } = await pair(profile);
  try {
    await control(session, 'delay 3000');
    await a.selectAudience('B', true);
    const sending = a.page.getByRole('group', { name: /^내 조건 .* \d+개 방으로 보내는 중이에요$/ });
    await Promise.all([a.postOffer(), expect(sending).toBeVisible()]);
    await b.board();
    await expect(b.receivedOffer('A')).toHaveCount(1);
    await b.acceptReceived('A', '구매');
    await a.openRoom('B');
    await a.input('메시지 입력', 'FAULT-SLOW 한 줄');
    await a.button('보내기').dblclick();
    await expect(a.chatLine('FAULT-SLOW 한 줄')).toHaveCount(1);
    await expect(a.sendingChat()).toBeVisible();
    await expect(b.text('FAULT-SLOW 한 줄')).toHaveCount(1);
    await control(session, 'reset');
    await dialogue(a, b, 'FAULT-SLOW');
    await done(a, b);
    await writeEvidence('FAULT-SLOW', { delayMs: 3000, relays: await relayEvents(session) });
  } finally { await control(session, 'reset'); }
});

test('FAULT-ORDER 실제 수신 EVENT 역순에도 최신 매물 한 건과 거두기', async ({ session, profile }) => {
  realOnly(session, 'A 게시·두 번 수정 중 B의 실제 수신 EVENT 보류 → 역순 전달 → 가장 큰 판 한 건 → withdraw 뒤 0건. EOSE는 보류 사건 뒤 전달.');
  const { a, b } = await pair(profile);
  await a.selectAudience('B', true);
  await b.board();
  b.wire.mode = 'hold';
  try {
    for (const [index, amount] of ['100000', '120000', '140000'].entries()) {
      const offset = a.wire.published.length;
      await a.postOffer(amount);
      await expect.poll(() => {
        const published = new Set(a.wire.published.slice(offset).filter(event => event.kind === 445).map(event => event.id));
        return b.wire.held.some(item => item.event && published.has(item.event.id));
      }, { message: `매물 판 ${index + 1}의 실제 수신 사건` }).toBe(true);
    }
    const order = b.wire.release(true);
    expect(new Set(order).size).toBeGreaterThanOrEqual(3);
    await expect(b.receivedOffer('A')).toHaveCount(1);
    await expect(b.receivedOffer('A')).toContainText('140,000');
    await a.withdraw();
    await expect(b.receivedOffer('A')).toHaveCount(0);
    await writeEvidence('FAULT-ORDER', { deliveredIds: order, finalReceivedOffers: 0 });
  } finally { b.wire.release(); }
});

test('FAULT-DUPLICATE 동일 EVENT 두 번 수신해도 매물·대화·완료 차감 한 번', async ({ session, profile }) => {
  realOnly(session, 'A/B 실제 수신 WebSocket EVENT를 동일 id로 두 번 전달 → 매물 한 건·대화 한 줄 → 완료 차감 한 번. relay duplicate의 OK 응답으로 대체하지 않음.');
  const { a, b } = await pair(profile);
  a.wire.mode = 'duplicate';
  b.wire.mode = 'duplicate';
  try {
    await openTrade(a, b);
    await dialogue(a, b, 'FAULT-DUPLICATE');
    await done(a, b);
    expect(a.wire.replayed.length).toBeGreaterThan(0);
    expect(b.wire.replayed.length).toBeGreaterThan(0);
    await a.board();
    await expect(a.page.getByRole('group', { name: /^내 조건 판매 · 원화 ₩90,000/ })).toHaveCount(1);
    await b.board();
    await expect(b.receivedOffer('A')).toHaveCount(1);
    await expect(b.receivedOffer('A')).toContainText('90,000');
    await writeEvidence('FAULT-DUPLICATE', { replayed: { A: a.wire.replayed, B: b.wire.replayed }, remainingAmount: '90000' });
  } finally { a.wire.mode = 'pass'; b.wire.mode = 'pass'; }
});
