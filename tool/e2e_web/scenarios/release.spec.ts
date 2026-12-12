import { createHash } from 'node:crypto';
import { test, expect } from '../fixtures';
import { connect, pair, pins, realOnly, round, relayEvents, writeEvidence, dialogue, payment, done } from '../flows';
import type { Profile } from '../driver';
import { measureOfferFrames } from '../measurement.mjs';

test.describe.configure({ timeout: 480_000 });

async function identityHash(profile: Profile) {
  await profile.board();
  await profile.openConnect();
  const code = await profile.copyCode();
  expect(code).toMatch(/^ilchon:[a-zA-Z0-9_-]+$/);
  const { pk } = JSON.parse(Buffer.from(code.slice('ilchon:'.length), 'base64url').toString()) as { pk: string };
  expect(pk).toMatch(/^[0-9a-f]{64}$/);
  return createHash('sha256').update(Buffer.from(pk, 'hex')).digest('hex');
}

async function profileState(profile: Profile) {
  const identity = await identityHash(profile);
  const contacts = await profile.contactCount();
  const storage = await profile.storageCounts();
  return { identity, contacts, storage };
}

async function migratedProfile(profile: Profile, before: Awaited<ReturnType<typeof profileState>>) {
  const html = profile.page.locator('html');
  await expect(html).toHaveAttribute('data-ilchon-schema', '2');
  await expect(html).toHaveAttribute('data-ilchon-migration-record', 'present');
  await expect(html).toHaveAttribute('data-ilchon-migration', 'complete');
  const after = await profileState(profile);
  expect(after.identity).toBe(before.identity);
  expect(after.contacts).toBe(before.contacts);
  const oldProfile = before.storage.databases['ilchon-dart-1'];
  const newProfile = after.storage.databases['ilchon-dart-1'];
  expect(oldProfile, '판 1의 공개 프로필 DB').toBeDefined();
  expect(newProfile, '판 2의 같은 프로필 DB').toBeDefined();
  expect(newProfile.data).toBe(oldProfile.data + 1);
  expect(profile.databaseWipes).toBe(0);
  return after;
}

async function updatePreserving(profile: Profile, pin: string, version = '2') {
  await profile.watchDatabaseWipes();
  const before = await profileState(profile);
  const worker = await profile.update(version, pin);
  const after = version === 'schema-v2' ? await migratedProfile(profile, before) : await profileState(profile);
  expect(after.contacts).toBe(before.contacts);
  expect(after.identity).toBe(before.identity);
  if (version === '2') expect(after.storage.databases).toEqual(before.storage.databases);
  expect(profile.databaseWipes).toBe(0);
  await writeEvidence(`update-${profile.name}`, { before, after, worker, wipeCalls: profile.databaseWipes });
}

test('R1 서로 등록 → 매물 수신 → 거래방 대화 → 받을 곳 → 양쪽 완료', async ({ session, profile }) => {
  realOnly(session, '판 1 설치 → 서로 코드 등록 → A 팔기 → B 구매 → 양방향 대화 → 받을 곳 → 둘 다 완료. 실제 중계 저장을 확인.');
  const a = await profile('A');
  const b = await profile('B');
  for (const peer of [a, b]) {
    let signedProofs = 0;
    peer.page.on('console', message => {
      if (message.text() === 'ILCHON_TEST_MDK_SIGNED_450') signedProofs++;
    });
    await peer.install(peer === a ? pins.A : pins.B);
    await expect(peer.button('조건')).toBeVisible();
    await writeEvidence(`R1-ready-${peer.name}`, { coreReadyAfterPin: true, signedKind450: signedProofs });
    expect(signedProofs, '첫 PIN 설치 중 실제 계정이 kind 450 신원 증명을 서명').toBe(1);
  }
  try {
    await connect(a, b);
  } finally {
    await writeEvidence('R1-connect-relays', {
      profiles: Object.fromEntries([a, b].map(peer => [peer.name, {
        published: peer.wire.published,
        received: peer.wire.received,
      }])),
      stored: await relayEvents(session),
    });
  }
  const before = await relayEvents(session);
  await round(a, b, 'R1');
  const after = await relayEvents(session);
  expect(Object.values(after).every(value => value.available)).toBe(true);
  expect(Object.entries(after).some(([name, value]) => value.events!.length > before[name].events!.length)).toBe(true);
  await writeEvidence('R1-relays', { before, after });
});

for (const id of ['R2', 'R3']) {
  test(`${id} ${id === 'R2' ? 'A만' : 'B도'} 판 2로 업데이트 후 재등록 없이 거래`, async ({ session, profile }) => {
    realOnly(session, '각 시험의 새 프로필에서 R1 실행 → 같은 출처에서 A만 판 2 → B 판 1 유지·새 거래 → R3은 B도 판 2·다시 새 거래. 서비스 워커·일촌 수·IDB 키 수 보존 확인.');
    expect(session.versions['2'], 'E2E_BUILD_V2=1 또는 E2E_WEB_ROOT_V2 필요').toBeTruthy();
    const { a, b } = await pair(profile);
    await round(a, b, `${id}-기준`);
    await expect.poll(() => b.workerVersion(), { timeout: 30_000 }).not.toBeNull();
    const bWorker = await b.workerVersion();
    await updatePreserving(a, pins.A);
    expect(await b.workerVersion()).toEqual(bWorker);
    const bDocument = await b.context.request.get(session.baseURL);
    expect(bDocument.headers()['x-e2e-build']).toBe('1');
    await round(a, b, `${id}-A2-B1`, '120000', '11000');
    if (id === 'R3') {
      await updatePreserving(b, pins.B);
      await round(a, b, 'R3-A2-B2', '140000', '12000');
    }
  });
}

test('R4 실제 형식 1→2 옮기기', async ({ session, profile }) => {
  realOnly(session, '형식 2가 실제 키 하나를 추가하는 시험 빌드로 R2·R3 반복. 일촌 수·IDB 키 수·공개키 해시 보존과 지우기 0 확인.');
  expect(session.versions['schema-v2'], 'E2E_BUILD_SCHEMA_V2=1 필요').toBeTruthy();
  const { a, b } = await pair(profile);
  await round(a, b, 'R4-기준');
  await updatePreserving(a, pins.A, 'schema-v2');
  expect((await b.context.request.get(session.baseURL)).headers()['x-e2e-build']).toBe('1');
  await round(a, b, 'R4-A2-B1', '120000', '11000');
  await updatePreserving(b, pins.B, 'schema-v2');
  await round(a, b, 'R4-A2-B2', '140000', '12000');
});

for (const boundary of ['afterSnapshot', 'afterApply', 'beforeDelete']) {
  test(`R5 옮기기 도중 강제 종료 (${boundary})`, async ({ session, profile }) => {
    realOnly(session, '실제 이전 경계의 저장 직후 CDP Page.crash → 같은 프로필 잠금 해제 → 이전 완료와 일촌·신원 키 보존 확인.');
    expect(session.versions['schema-v2'], 'E2E_BUILD_SCHEMA_V2=1 필요').toBeTruthy();
    const { a, b } = await pair(profile);
    const before = await profileState(a);
    await a.watchDatabaseWipes();
    await a.page.evaluate(point => sessionStorage.setItem('ilchon-e2e-pause-migration', point), boundary);
    await a.switchBuild('schema-v2');
    await a.reload();
    await a.beginUnlock(pins.A);
    await expect(a.page.locator('html')).toHaveAttribute('data-ilchon-migration', boundary);
    await a.crashAndReopen();
    await a.unlock(pins.A);
    const after = await migratedProfile(a, before);
    await round(a, b, `R5-${boundary}`);
    await writeEvidence(`migration-${boundary}`, { before, after, crashes: a.crashes.length, wipeCalls: a.databaseWipes });
  });
}

test('R6 한쪽 통로 상태 손실 뒤 자동 재개', async ({ session, profile }) => {
  realOnly(session, 'R1 → A만 통로 상태를 한 번 지우는 시험 빌드 → 같은 PIN으로 재개 → 저장된 일촌으로 자동 재연결 → 재등록 없이 새 매물·대화·완료.');
  expect(session.versions['channel-reset'], 'E2E_BUILD_CHANNEL_RESET=1 또는 E2E_WEB_ROOT_CHANNEL_RESET 필요').toBeTruthy();
  const { a, b } = await pair(profile);
  await round(a, b, 'R6-기준');
  const count = await a.contactCount();
  const offsets = [a, b].map(peer => ({ peer, published: peer.wire.published.length, received: peer.wire.received.length }));
  let contactsAfter: number | null = null;
  try {
    await a.switchBuild('channel-reset');
    await a.reload();
    await a.unlock(pins.A);
    await a.switchBuild('1');
    contactsAfter = await a.contactCount();
    expect(contactsAfter).toBe(count);
    await a.board();
    await b.board();
    await a.withdraw();
    await expect(b.receivedOffer('A')).toHaveCount(0);
    await a.selectAudience('B', true);
    await a.postOffer('120000');
    const received = b.receivedOffer('A');
    await expect(received).toHaveCount(1);
    await expect(received).toHaveAccessibleName(/120,000/);
    await b.acceptReceived('A', '구매');
    await a.openRoom('B');
    await dialogue(a, b, 'R6-통로재개');
    const tradedAmount = '20000';
    await payment(a, b, 'R6-통로재개', tradedAmount);
    await done(a, b, tradedAmount);
  } finally {
    await writeEvidence('R6-channel', {
      contactsBefore: count, contactsAfter,
      profiles: Object.fromEntries(offsets.map(({ peer, published, received }) => [peer.name, {
        published: peer.wire.published.slice(published),
        received: peer.wire.received.slice(received),
      }])),
      stored: await relayEvents(session),
    });
  }
});

test('R7 지운 프로필의 12단어 복구와 수신자 재선택', async ({ session, profile }) => {
  realOnly(session, 'R1 뒤 A/B/C 등록·암호화 백업 중계 보관 확인 → A 사이트 데이터 전체 삭제 → 12단어로 백업 복구 → 전원 제외 상태에서 발신 0 → B만 선택하면 B 한 건·C 0건 → 재스캔 없이 거래 → A 새로고침 후 새 PIN으로 잠금 해제.');
  const { a, b, words } = await pair(profile);
  const restoredPin = '384729';
  await round(a, b, 'R7-기준');
  const c = await profile('C');
  await c.install('295738');
  const previousBackups = new Set(a.wire.published.filter(event => event.kind === 30078).map(event => event.id));
  await a.board();
  // 앱이 10초와 40초에 연결을 다시 요청하므로 두 번째 요청의 응답까지 관찰한다.
  await connect(a, c, 'C', 'A', true, 60_000);
  await expect.poll(async () => {
    const backups = a.wire.published.filter(event => event.kind === 30078 && !previousBackups.has(event.id));
    const relays = await relayEvents(session);
    return backups.some(event => Object.values(relays).filter(relay => relay.events?.some(stored => stored.id === event.id)).length >= 2);
  }, { timeout: 30_000, message: 'C까지 포함한 A의 새 암호화 백업이 여러 중계에 보관됨' }).toBe(true);
  const contacts = await a.contactCount();
  await a.clearSiteData();
  const profiles = [a, b, c];
  const restoredSentBefore = profiles.map(peer => peer.wire.published.length);
  const beforeRestore = await relayEvents(session);
  await a.restore(words, restoredPin, true);
  expect(await a.contactCount()).toBe(contacts);
  await a.openAudience();
  for (const name of ['B', 'C']) {
    const recipient = a.page.getByRole('switch', { name: new RegExp(`^${name}(?:\\s|$)`) });
    await expect(recipient).toBeVisible();
    await expect(recipient).toBeChecked({ checked: false });
  }
  await a.evidence('복구한 수신자 제외');
  for (const name of ['B', 'C']) {
    await a.openContacts();
    const contact = a.contact(name);
    await expect(contact).toBeVisible();
    await contact.click();
    await expect(a.page.getByRole('heading', { name, exact: true })).toBeVisible();
    // 복구한 일촌의 새 통로가 열려야 상대 화면에서 옛 방의 매물이 사라진다.
    await expect(a.page.locator('flt-semantics-host')).toMatchAriaSnapshot(
      '- text: /연결 상태 연결됨/', { timeout: 90_000 },
    );
    await a.evidence(`복구한 일촌 ${name} 연결`);
  }
  await b.board();
  await c.board();
  await expect(b.receivedOffer('A')).toHaveCount(0);
  const sentBefore = profiles.map(peer => peer.wire.published.length);
  const before = await relayEvents(session);
  const duringRelaySnapshot = a.wire.published.slice(sentBefore[0]).filter(event => event.kind === 445);
  await a.postOffer('160000');
  await expect(a.button('받을 일촌 선택')).toBeVisible();
  // A negative delivery assertion needs an observation window after the send state has settled.
  await a.page.waitForTimeout(2000);
  const afterNoAudience = await relayEvents(session);
  const noAudienceEnd = profiles.map(peer => peer.wire.published.length);
  const groupEvents = a.wire.published.slice(sentBefore[0], noAudienceEnd[0]).filter(event => event.kind === 445);
  const proof = measureOfferFrames(
    before, afterNoAudience,
    profiles.flatMap((peer, index) => peer.wire.published.slice(sentBefore[index], noAudienceEnd[index])),
    profiles.flatMap(peer => peer.groupFrames),
  );
  const restoreProof = measureOfferFrames(
    beforeRestore, afterNoAudience,
    profiles.flatMap((peer, index) => peer.wire.published.slice(restoredSentBefore[index], noAudienceEnd[index])),
    profiles.flatMap(peer => peer.groupFrames),
  );
  const noAudience = {
    publishedGroupEvents: groupEvents.length,
    publishedGroupEventIds: [...new Set(groupEvents.map(event => event.id))],
    groupEventIdsBeforePosting: [...new Set(duringRelaySnapshot.map(event => event.id))],
    relays: afterNoAudience,
    proof,
    restoreProof,
  };
  await writeEvidence('R7-no-audience', noAudience);
  await expect(b.receivedOffer('A')).toHaveCount(0);
  await expect(c.receivedOffer('A')).toHaveCount(0);
  expect(Object.keys(before)).toHaveLength(session.relays.length);
  expect(proof.available, '측정 전후 모든 시험 중계에 조회 완료').toBe(true);
  expect(proof.unclassified, '측정 구간의 모든 그룹 이벤트에 확인된 메시지 종류가 있음').toEqual([]);
  expect(proof.notices, '고른 일촌이 없을 때 매물 알림 발신 0건').toEqual([]);
  expect(restoreProof.available).toBe(true);
  expect(restoreProof.unclassified).toEqual([]);
  expect(restoreProof.notices, '새 프로필로 복구를 시작한 뒤에도 매물 알림 발신 0건').toEqual([]);
  const beforeSelection = await relayEvents(session);
  const selectedBefore = profiles.map(peer => peer.wire.published.length);
  const selectionGap = measureOfferFrames(
    afterNoAudience, beforeSelection,
    profiles.flatMap((peer, index) => peer.wire.published.slice(noAudienceEnd[index], selectedBefore[index])),
    profiles.flatMap(peer => peer.groupFrames),
  );
  expect(selectionGap.available).toBe(true);
  expect(selectionGap.unclassified).toEqual([]);
  expect(selectionGap.notices, '제외 상태 측정 종료부터 B 선택 구간 시작까지 매물 알림 발신 0건').toEqual([]);
  const beforeSelectionIds = new Set([
    ...a.wire.published.slice(0, selectedBefore[0]).map(event => event.id),
    ...Object.values(beforeSelection).flatMap(relay => (relay.events ?? []).map(event => event.id)),
  ]);
  await a.selectAudience('B', true);
  await a.postOffer('180000');
  await expect(b.receivedOffer('A')).toHaveCount(1);
  await expect(b.receivedOffer('A')).toHaveAccessibleName(/180,000/);
  await expect(c.receivedOffer('A')).toHaveCount(0);
  const selectedProof = measureOfferFrames(
    beforeSelection, await relayEvents(session),
    a.wire.published.slice(selectedBefore[0]),
    profiles.flatMap(peer => peer.groupFrames),
  );
  await writeEvidence('R7-before-selection', selectionGap);
  expect(selectedProof.available).toBe(true);
  expect(selectedProof.unclassified).toEqual([]);
  await b.acceptReceived('A', '구매');
  await a.openRoom('B');
  await expect(a.text(/(?:^|\s)연결됨(?:\s|$)/)).toBeVisible({ timeout: 90_000 });
  const beforeBChat = b.wire.published.length;
  const beforeAReceive = a.wire.received.length;
  await dialogue(a, b, 'R7-복구');
  const receivedByA = new Set(a.wire.received.slice(beforeAReceive).map(event => event.id));
  const chatIds = new Set(b.groupFrames.filter(frame => frame.type === 'chat').map(frame => frame.id));
  const groups = new Set(b.wire.published.slice(beforeBChat)
    .filter(event => event.group && chatIds.has(event.id) && receivedByA.has(event.id))
    .map(event => event.group));
  expect([...groups], '복구 후 B가 보낸 대화를 A가 받은 그룹').toHaveLength(1);
  const [abGroup] = groups;
  await writeEvidence('R7-selected-audience', { ...selectedProof, abGroup });
  expect(selectedProof.events.some(event => event.type === 'offer' && event.group === abGroup &&
    !beforeSelectionIds.has(event.id) && event.attempts > 0 && event.storedOn.length > 0),
    '선택 구간에서 A가 새로 발행한 A–B 그룹 매물이 중계에 저장됨').toBe(true);
  expect(selectedProof.events.filter(event => event.type === 'offer' && !beforeSelectionIds.has(event.id))
    .every(event => event.group === abGroup), '선택 구간의 새 매물은 A–B 그룹에만 발행됨').toBe(true);
  await done(a, b, '12000');
  await c.reload();
  await c.unlock('295738');
  await expect(c.receivedOffer('A')).toHaveCount(0);
  await a.reload();
  const restartUnlockMs = await a.unlock(restoredPin);
  const contactsAfterRestart = await a.contactCount();
  expect(contactsAfterRestart).toBe(contacts);
  await writeEvidence('R7-restore', { contactsBefore: contacts, contactsAfterRestart, restartUnlockMs, before, noAudience, after: await relayEvents(session) });
});
