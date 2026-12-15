import fs from 'node:fs/promises';
import path from 'node:path';
import { createHash } from 'node:crypto';
import { createBase58check } from '@scure/base';
import { test, expect, type Session } from './fixtures';
import type { Profile } from './driver';

export const pins = { A: '583927', B: '746291' };
const sha256 = (bytes: Uint8Array) => createHash('sha256').update(bytes).digest();
const base58check = createBase58check(sha256);

export function paymentAddress(tag: string) {
  return base58check.encode(Uint8Array.from([0, ...sha256(Buffer.from(`e2e-public-address:${tag}`)).subarray(0, 20)]));
}
export type Profiles = (name: string) => Promise<Profile>;

export function realOnly(session: Session, plan: string) {
  test.info().annotations.push({ type: 'plan', description: plan });
  test.skip(session.core !== 'real', `real-core 필요: ${plan}`);
}

export async function connect(a: Profile, b: Profile, nameAtA = 'B', nameAtB = 'A', real = true, connectionTimeout?: number) {
  await a.openConnect();
  const codeA = await a.copyCode();
  await b.openConnect();
  const codeB = await b.copyCode();
  if (real) expect(codeA, '두 프로필은 서로 다른 실제 신원이어야 함').not.toBe(codeB);
  await Promise.all([a.submitCode(codeB), b.submitCode(codeA)]);
  await Promise.all([a.waitForConnection(connectionTimeout), b.waitForConnection(connectionTimeout)]);
  await Promise.all([a.nameContact(nameAtA), b.nameContact(nameAtB)]);
}

export async function pair(profile: Profiles, real = true) {
  const a = await profile('A');
  const b = await profile('B');
  const words = await a.install(pins.A);
  await b.install(pins.B);
  await connect(a, b, 'B', 'A', real);
  return { a, b, words };
}

export async function openTrade(a: Profile, b: Profile, amount = '100000') {
  await a.board();
  if (await a.button('내리기').isVisible()) {
    await a.withdraw();
    await b.board();
    await expect(b.receivedOffer('A')).toHaveCount(0);
  }
  await a.selectAudience('B', true);
  await a.postOffer(amount, '판매');
  await b.board();
  await expect(b.receivedOffer('A')).toHaveCount(1);
  await b.acceptReceived('A', '구매');
  await a.openRoom('B');
}

export async function dialogue(a: Profile, b: Profile, tag: string) {
  await b.chat(`${tag} B에서 A로`);
  await expect(a.text(`${tag} B에서 A로`)).toHaveCount(1);
  await a.chat(`${tag} A에서 B로`);
  await expect(b.text(`${tag} A에서 B로`)).toHaveCount(1);
}

export async function payment(a: Profile, b: Profile, tag: string, amount = '10000') {
  const address = paymentAddress(tag);
  if (b.isWebKit) await b.page.bringToFront();
  await b.openReceive();
  await b.input('받을 금액', amount);
  await b.input('비트코인 받을 곳', address);
  await expect(b.button('보내기')).toBeEnabled();
  await b.button('보내기').click();
  await expect(b.field('메시지 입력')).toBeVisible();
  // The test KRW ticker prices 1 BTC at ₩100,000,000 and these offers have no premium.
  const sats = Number(amount).toLocaleString('ko-KR');
  for (const peer of [a, b]) {
    if (peer.isWebKit) await peer.page.bringToFront();
    const card = peer.page.getByRole('group', { name: /^온체인 주소 / }).last();
    await expect(card).toHaveAccessibleName(new RegExp(`^온체인 주소 ${sats} sats(?:\\s|$)`));
    const copy = card.getByRole('button', { name: '주소만 복사', exact: true });
    await expect(copy).toHaveCount(1);
    await copy.click();
    expect(await peer.page.evaluate(() => navigator.clipboard.readText())).toBe(address);
  }
  await a.evidence('상대받을곳수신');
}

export async function done(a: Profile, b: Profile, amount = '10000') {
  const completed = /두 사람 모두 완료로 표시했어요/;
  const displayAmount = `₩${Number(amount).toLocaleString('ko-KR')}`;
  const peerMark = `상대가 ${displayAmount} 거래를 완료로 표시했어요`;
  for (const peer of [a, b]) {
    await expect(peer.text(completed)).toBeHidden();
    await expect(peer.button('거래 완료')).toBeEnabled();
  }
  await a.complete(amount);
  await expect(a.text(new RegExp(`내가 ${displayAmount} 완료로 표시했어요`))).toBeVisible();
  await expect(b.text(peerMark)).toHaveCount(1);
  await expect(b.button(`나도 ${displayAmount} 완료로 표시`)).toBeEnabled();
  await b.complete(amount);
  await expect(a.text(peerMark)).toHaveCount(1);
  await expect(a.text(completed)).toBeVisible();
  await expect(b.text(completed)).toBeVisible();
}

export async function round(a: Profile, b: Profile, tag: string, amount = '100000', tradedAmount = '10000') {
  await a.board();
  await b.board();
  await openTrade(a, b, amount);
  await dialogue(a, b, tag);
  await payment(a, b, tag, tradedAmount);
  await done(a, b, tradedAmount);
}

export async function relayEvents(session: Session): Promise<Record<string, {
  available: boolean;
  events: { id: string; kind: number; group?: string; createdAtS?: number }[] | null;
}>> {
  const response = await fetch(`${session.baseURL}/__e2e/events`);
  expect(response.ok).toBe(true);
  return response.json();
}

export async function control(session: Session, cmd: string, relay = 'all') {
  const response = await fetch(`http://127.0.0.1:${session.ports.ctl}/ctl`, { method: 'POST', headers: { 'content-type': 'application/json' }, body: JSON.stringify({ relay, cmd }) });
  const result = await response.json();
  expect(result.ok, JSON.stringify(result)).toBe(true);
}

export async function writeEvidence(name: string, value: unknown) {
  const target = test.info().outputPath(`${name}.json`);
  await fs.mkdir(path.dirname(target), { recursive: true });
  await fs.writeFile(target, JSON.stringify(value, null, 2));
  await test.info().attach(name, { path: target, contentType: 'application/json' });
}

export async function assertConversation(a: Profile, b: Profile, prefix: string, messages: string[]) {
  const { conversationResult } = await import('./measurement.mjs');
  const result: Record<string, ReturnType<typeof conversationResult> & { actual: string[] }> = {};
  for (const profile of [a, b]) {
    await expect.poll(() => profile.conversation(prefix), { timeout: 30_000 }).toEqual(messages);
    const actual = await profile.conversation(prefix, true);
    result[profile.name] = { ...conversationResult(messages, actual), actual };
  }
  return result;
}
