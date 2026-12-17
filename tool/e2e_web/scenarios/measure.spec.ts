import { test, expect } from '../fixtures';
import { assertConversation, openTrade, pair, pins, realOnly, relayEvents, writeEvidence } from '../flows';
import { measureChatFrames, partialConversationResult } from '../measurement.mjs';
import type { Profile } from '../driver';

test.describe.configure({ timeout: 600_000 });

test('MEASURE-60 두 프로필 사이 60통 연속 대화와 중계 사건 대조', async ({ session, profile }) => {
  realOnly(session, 'A/B 설치·상호 등록·실제 거래방 → 번갈아 60통 전송 → 양쪽 화면의 60줄·순서·잃음 0·중복 0 → 중계 accepted id·계수 대조 → JSON.');
  const expected = Array.from({ length: 60 }, (_, index) => `MEASURE60-${String(index + 1).padStart(3, '0')}`);
  let profiles: Profile[] = [];
  let completed = false;
  const report: Record<string, unknown> = { id: 'MEASURE-60', expected: 60, expectedMessages: expected };
  try {
    const { a, b } = await pair(profile);
    profiles = [a, b];
    await openTrade(a, b);
    const before = await relayEvents(session);
    const offsets = profiles.map(item => ({ wire: item.wire.published.length, trace: item.groupFrames.length, received: item.wire.received.length }));
    for (const [index, message] of expected.entries()) {
      const sender = profiles[index % 2];
      const receiver = profiles[(index + 1) % 2];
      await sender.chat(message, false);
      await expect(receiver.text(message)).toHaveCount(1);
    }
    report.screens = await assertConversation(a, b, 'MEASURE60', expected);
    const after = await relayEvents(session);
    const frames = measureChatFrames(
      before, after,
      profiles.flatMap((item, index) => item.wire.published.slice(offsets[index].wire)),
      profiles.flatMap((item, index) => item.groupFrames.slice(offsets[index].trace)),
    );
    report.relays = { before, after, ...frames };
    if (frames.unlabelledIds.length) {
      test.info().annotations.push({ type: 'unlabelled-group-events', description: String(frames.unlabelledIds.length) });
    }
    expect(frames.comparison.available).toBe(true);
    expect(frames.comparison.missingPublished).toEqual([]);
    expect(frames.invalidIds).toEqual([]);
    expect(frames.chatIds).toHaveLength(expected.length);
    expect(frames.uniqueMessages).toBe(expected.length);
    expect(frames.comparison.addedUnique).toBeGreaterThanOrEqual(expected.length);
    for (const [index, sender] of profiles.entries()) {
      const peer = 1 - index;
      const received = new Set(profiles[peer].wire.received.slice(offsets[peer].received).map(event => event.id));
      const sent = new Set(sender.wire.published.slice(offsets[index].wire).map(event => event.id));
      const chats = frames.chatIds.filter(id => sent.has(id));
      expect(chats).toHaveLength(expected.length / 2);
      expect(chats.filter(id => !received.has(id))).toEqual([]);
    }
    const stats = await (await fetch(`${session.baseURL}/__e2e/stats`)).json();
    for (const [name, relay] of Object.entries(after)) expect(stats[name].acceptedUniqueEvents).toBe(relay.events!.length);
    report.counts = stats;
    completed = true;
  } finally {
    report.completed = completed;
    if (!completed) report.partialScreens = Object.fromEntries(await Promise.all(profiles.map(async item => [
      item.name, await partialConversationResult(expected, () => item.conversation('MEASURE60')),
    ])));
    await writeEvidence('MEASURE-60', report);
  }
});

test('MEASURE-KILL19 전송 중 송신·수신 교대 19회 CDP 강제 종료 후 잃음·중복 0', async ({ session, profile }) => {
  test.setTimeout(900_000);
  realOnly(session, '실제 거래방에서 19통 전송. 각 EVENT를 보내기 직전에 보류해 전송 중을 확인 → 홀수 송신·짝수 수신 Page.crash → 같은 context PIN 재개 → 직접 재전송 없이 outbox·catch-up으로 수신 → 최종 19줄·잃음 0·중복 0 JSON.');
  const expected = Array.from({ length: 19 }, (_, index) => `KILL19-${String(index + 1).padStart(3, '0')}`);
  const rounds: object[] = [];
  let profiles: Profile[] = [];
  let completed = false;
  const report: Record<string, unknown> = { id: 'MEASURE-KILL19', expectedCrashes: 19, expectedMessages: expected, rounds };
  try {
    const { a, b } = await pair(profile);
    profiles = [a, b];
    await openTrade(a, b);
    const before = await relayEvents(session);
    for (const [index, message] of expected.entries()) {
      const target = index % 2 === 0 ? a : b;
      await a.input('메시지 입력', message);
      a.wire.holdOutgoing = true;
      try {
        await a.button('보내기').click();
        await expect(a.chatLine(message)).toHaveCount(1);
        await expect(a.sendingChat()).toBeVisible();
        const heldChat = () => {
          const chatIds = new Set(a.groupFrames.filter(frame => frame.type === 'chat').map(frame => frame.id));
          return a.wire.published.find(frame => chatIds.has(frame.id) && a.wire.outgoing.some(item => item.id === frame.id));
        };
        await expect.poll(() => heldChat()?.frameHash, { message: '앱이 실제로 발행한 대화 EVENT를 보류' }).toBeTruthy();
        const held = heldChat()!;
        await target.crashAndReopen();
        a.wire.releaseOutgoing({ discard: target === a });
        const resumedFrom = a.wire.published.length;
        await target.unlock(target === a ? pins.A : pins.B);
        await target.openRoom(target === a ? 'B' : 'A');
        await expect(b.text(message)).toHaveCount(1);
        await expect(a.sendingChat()).toBeHidden();
        if (target === a) {
          expect(a.wire.published.slice(resumedFrom).some(frame => frame.id === held.id && frame.frameHash === held.frameHash),
            '송신자 재시작 뒤 같은 서명 EVENT 바이트를 다시 발행').toBe(true);
        }
        rounds.push({ number: index + 1, message, killed: target.name, role: target === a ? 'sender' : 'receiver', heldId: held.id, crash: target.crashes.at(-1), recovered: true });
        await target.evidence(`KILL19-${index + 1}-재개`);
      } finally { a.wire.releaseOutgoing({ discard: true }); }
    }
    expect(a.crashes.length + b.crashes.length).toBe(19);
    report.screens = await assertConversation(a, b, 'KILL19', expected);
    report.relays = { before, after: await relayEvents(session) };
    completed = true;
  } finally {
    report.completed = completed;
    report.actualCrashes = profiles.reduce((sum, item) => sum + item.crashes.length, 0);
    if (!completed) report.partialScreens = Object.fromEntries(await Promise.all(profiles.map(async item => [
      item.name, await partialConversationResult(expected, () => item.conversation('KILL19')),
    ])));
    await writeEvidence('MEASURE-KILL19', report);
  }
});
