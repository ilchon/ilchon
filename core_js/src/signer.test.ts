import assert from 'node:assert/strict'
import { describe, test } from 'node:test'
import { hexToBytes, utf8ToBytes } from '@noble/hashes/utils.js'
import { base64urlnopad } from '@scure/base'
import { getEventHash, verifyEvent, type NostrEvent } from 'applesauce-core/helpers/event'
import { generateSecretKey, getPublicKey } from 'applesauce-core/helpers/keys'
import { PrivateKeySigner } from 'applesauce-signers'
import { api, useTestBackend, type Envelope } from './facade'
import { secretFromMnemonic } from './seed'
import { GIFT_WRAP_KIND, GROUP_RECOVERY_KIND, MAX_TIMESTAMP_JITTER_S, SEAL_KIND, WELCOME_KIND, type UnsignedNostrEvent } from './signer'
import { memoryBackend, type MemoryBackend } from './store/backend'

const noLock = () => import('./vault/no-lock')
const none = JSON.stringify({ kind: 'none' })
const HEX128 = /^[0-9a-f]{128}$/

const WORDS_A = 'leader monkey parrot ring guide accident before fence cannon height naive bean'
const WORDS_B = 'abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon about'

const SECRET_HEX_A = secretFromMnemonic(WORDS_A)
const SECRET_HEX_B = secretFromMnemonic(WORDS_B)
const SECRET_BYTES_A = hexToBytes(SECRET_HEX_A)
const SECRET_BYTES_B = hexToBytes(SECRET_HEX_B)
const PUBKEY_A = getPublicKey(SECRET_BYTES_A)
const PUBKEY_B = getPublicKey(SECRET_BYTES_B)

const SECRET_NEEDLES = [
  SECRET_HEX_A,
  SECRET_HEX_A.toUpperCase(),
  SECRET_HEX_A.slice(0, 16),
  SECRET_HEX_A.slice(0, 16).toUpperCase(),
  Buffer.from(SECRET_BYTES_A).toString('base64'),
  base64urlnopad.encode(SECRET_BYTES_A),
  SECRET_HEX_B,
  SECRET_HEX_B.toUpperCase(),
  SECRET_HEX_B.slice(0, 16),
  SECRET_HEX_B.slice(0, 16).toUpperCase(),
  Buffer.from(SECRET_BYTES_B).toString('base64'),
  base64urlnopad.encode(SECRET_BYTES_B),
]

const seenEnvelopes: string[] = []

function record<T>(env: Envelope<T>): Envelope<T> {
  seenEnvelopes.push(JSON.stringify(env))
  return env
}

function assertNoSecretLeaks(serialized: string, label: string): void {
  for (const needle of SECRET_NEEDLES) {
    assert.equal(serialized.includes(needle), false, `${label} must not contain secret material`)
  }
}

function fresh(): MemoryBackend {
  const backend = memoryBackend()
  useTestBackend(backend, noLock)
  return backend
}

function b64Json(value: unknown): string {
  return base64urlnopad.encode(utf8ToBytes(JSON.stringify(value)))
}

function idRecordOp(words: string, pubkey: string, createdAtS = 1767225600) {
  return { op: 'put', key: 'id:record', value: b64Json({ words, createdAtS, pubkey }) }
}

async function openVault(initial: unknown[] = []): Promise<string> {
  const created = await api.vaultCreate(none, JSON.stringify(initial))
  assert.equal(created.ok, true)
  if (!created.ok) throw new Error('vaultCreate failed')
  return created.value
}

async function openVaultFor(words: string, pubkey: string): Promise<string> {
  return openVault([idRecordOp(words, pubkey)])
}

function makeUnsigned(pubkey: string, kind: number, content: string, tags: string[][] = [], createdAt = 1767225600): UnsignedNostrEvent {
  const template = { pubkey, created_at: createdAt, kind, tags, content }
  return { id: getEventHash(template), ...template }
}

function flipLastHexChar(hex: string): string {
  const last = hex.at(-1)
  return `${hex.slice(0, -1)}${last === '0' ? '1' : '0'}`
}

function assertFail(env: Envelope<unknown>, code: string): void {
  assert.deepEqual(env, { ok: false, code })
}

async function buildGiftWrap(options: {
  sealSignerKey: Uint8Array
  recipientPubkey: string
  rumor: unknown
  sealKind?: number
  tamperSealSig?: boolean
  tamperWrapSig?: boolean
  wrapKind?: number
  wrapTags?: string[][]
}): Promise<NostrEvent> {
  const sealSigner = new PrivateKeySigner(options.sealSignerKey)
  const sealContent = await sealSigner.nip44.encrypt(options.recipientPubkey, JSON.stringify(options.rumor))
  const seal = await sealSigner.signEvent({
    kind: options.sealKind ?? SEAL_KIND,
    created_at: Math.floor(Date.now() / 1000) - 60,
    tags: [],
    content: sealContent,
  })
  if (options.tamperSealSig) {
    seal.sig = flipLastHexChar(seal.sig)
  }

  const ephemeral = generateSecretKey()
  try {
    const wrapSigner = new PrivateKeySigner(ephemeral)
    const wrapContent = await wrapSigner.nip44.encrypt(options.recipientPubkey, JSON.stringify(seal))
    const wrap = await wrapSigner.signEvent({
      kind: options.wrapKind ?? GIFT_WRAP_KIND,
      created_at: Math.floor(Date.now() / 1000) - 120,
      tags: options.wrapTags ?? [['p', options.recipientPubkey]],
      content: wrapContent,
    })
    if (options.tamperWrapSig) {
      wrap.sig = flipLastHexChar(wrap.sig)
    }
    return wrap
  } finally {
    ephemeral.fill(0)
  }
}

describe('facade signer', { concurrency: false }, () => {
  test('fails with not-allowed when no session or no id:record exists', async () => {
    fresh()
    const eventA = makeUnsigned(PUBKEY_A, 1, 'hello')
    const rumorA = makeUnsigned(PUBKEY_A, WELCOME_KIND, 'welcome')

    assertFail(record(await api.signEvent(JSON.stringify(eventA))), 'not-allowed')
    assertFail(record(await api.wrapWelcome(JSON.stringify(rumorA), PUBKEY_B)), 'not-allowed')
    assertFail(record(await api.unwrapGift(JSON.stringify({ kind: GIFT_WRAP_KIND }))), 'not-allowed')

    await openVault([])
    assertFail(record(await api.signEvent(JSON.stringify(eventA))), 'not-allowed')
    assertFail(record(await api.wrapWelcome(JSON.stringify(rumorA), PUBKEY_B)), 'not-allowed')
    assertFail(record(await api.unwrapGift(JSON.stringify({ kind: GIFT_WRAP_KIND }))), 'not-allowed')
  })

  test('fails with crypto-failed when id:record is mismatched, corrupt, or unreadable', async () => {
    const backend = fresh()
    const eventA = makeUnsigned(PUBKEY_A, 1, 'hello')
    const rumorA = makeUnsigned(PUBKEY_A, WELCOME_KIND, 'welcome')

    // Pubkey does not match words
    await openVault([idRecordOp(WORDS_A, PUBKEY_B)])
    assertFail(record(await api.signEvent(JSON.stringify(eventA))), 'crypto-failed')
    assertFail(record(await api.wrapWelcome(JSON.stringify(rumorA), PUBKEY_B)), 'crypto-failed')
    assertFail(record(await api.unwrapGift(JSON.stringify({ kind: GIFT_WRAP_KIND }))), 'invalid-gift')

    // Invalid words
    await api.vaultWipe()
    await openVault([idRecordOp('not valid bip39 words here at all nope', PUBKEY_A)])
    assertFail(record(await api.signEvent(JSON.stringify(eventA))), 'crypto-failed')

    // Non-JSON id:record bytes
    await api.vaultWipe()
    await openVault([{ op: 'put', key: 'id:record', value: base64urlnopad.encode(utf8ToBytes('{not-json')) }])
    assertFail(record(await api.signEvent(JSON.stringify(eventA))), 'crypto-failed')

    // Damaged ciphertext in storage must map to crypto-failed, never leaking storage-damaged
    await api.vaultWipe()
    await openVaultFor(WORDS_A, PUBKEY_A)
    const [sealedKey] = [...backend.raw().data.keys()]
    assert.ok(sealedKey)
    const rawCipher = backend.raw().data.get(sealedKey)!.slice()
    rawCipher[rawCipher.length - 1]! ^= 0xff
    await backend.put(sealedKey, rawCipher)
    assertFail(record(await api.signEvent(JSON.stringify(eventA))), 'crypto-failed')
    assertFail(record(await api.unwrapGift(JSON.stringify({ kind: GIFT_WRAP_KIND }))), 'invalid-gift')
  })

  test('signEvent rejects bad inputs, foreign pubkey, bad id, or present sig, and produces verifiable Schnorr signatures', async () => {
    fresh()
    await openVaultFor(WORDS_A, PUBKEY_A)

    const valid = makeUnsigned(PUBKEY_A, 1, 'sign me', [['t', 'ilchon']])
    const foreign = makeUnsigned(PUBKEY_B, 1, 'not mine')
    const wrongId = { ...valid, id: flipLastHexChar(valid.id) }
    const withSig = { ...valid, sig: '0'.repeat(128) }
    const withNullSig = { ...valid, sig: null }
    const badKind = { ...valid, kind: 70000 }
    const badCreatedAt = { ...valid, created_at: -1 }
    const badTags = { ...valid, tags: [['ok', 123]] }

    assertFail(record(await api.signEvent(123)), 'bad-input')
    assertFail(record(await api.signEvent('{')), 'bad-input')
    assertFail(record(await api.signEvent('[]')), 'bad-input')
    assertFail(record(await api.signEvent(JSON.stringify(foreign))), 'bad-input')
    assertFail(record(await api.signEvent(JSON.stringify(wrongId))), 'bad-input')
    assertFail(record(await api.signEvent(JSON.stringify(withSig))), 'bad-input')
    assertFail(record(await api.signEvent(JSON.stringify(withNullSig))), 'bad-input')
    assertFail(record(await api.signEvent(JSON.stringify(badKind))), 'bad-input')
    assertFail(record(await api.signEvent(JSON.stringify(badCreatedAt))), 'bad-input')
    assertFail(record(await api.signEvent(JSON.stringify(badTags))), 'bad-input')

    const signed = record(await api.signEvent(JSON.stringify(valid)))
    assert.equal(signed.ok, true)
    if (!signed.ok) return
    assert.match(signed.value, HEX128)
    assert.equal(verifyEvent({ ...valid, sig: signed.value }), true)
  })

  test('signs relay lists and verifies the event signature, hash, kind, and author without an unlocked vault', async () => {
    fresh()
    const createdAt = 1767225600
    const routerTags = [['r', 'wss://relay.example']]
    const inboxTags = [['relay', 'wss://relay.example']]
    assertFail(await api.signRelayList(10002, JSON.stringify(routerTags), createdAt), 'not-allowed')
    const session = await openVaultFor(WORDS_A, PUBKEY_A)
    assertFail(await api.signRelayList(30443, '[]', createdAt), 'bad-input')
    assertFail(await api.signRelayList(10002, '[["r",1]]', createdAt), 'bad-input')
    assertFail(await api.signRelayList(10050, '[]', -1), 'bad-input')
    const lists: NostrEvent[] = []
    for (const [kind, tags] of [[10002, routerTags], [10050, inboxTags]] as const) {
      const signed = record(await api.signRelayList(kind, JSON.stringify(tags), createdAt))
      assert.ok(signed.ok)
      const event = JSON.parse(signed.value) as NostrEvent
      assert.deepEqual(event, { ...makeUnsigned(PUBKEY_A, kind, '', tags, createdAt), sig: event.sig })
      assert.equal(verifyEvent(event), true)
      lists.push(event)
    }
    const keyPackage = await new PrivateKeySigner(SECRET_BYTES_A).signEvent({
      kind: 30443,
      created_at: createdAt,
      content: 'a2V5LXBhY2thZ2U=',
      tags: [['d', 'key-package']],
    })
    assert.deepEqual(await api.vaultLock(session), { ok: true, value: null })
    assertFail(await api.verifyRelayEvent('not-json', PUBKEY_A, 10002), 'bad-input')
    assertFail(await api.verifyRelayEvent(JSON.stringify(keyPackage), PUBKEY_A, 1), 'bad-input')
    assertFail(await api.verifyRelayEvent(JSON.stringify(keyPackage), 'bad-pubkey', 30443), 'bad-input')
    for (const event of [...lists, keyPackage]) {
      const eventJson = JSON.stringify(event)
      assert.deepEqual(await api.verifyRelayEvent(eventJson, PUBKEY_A, event.kind), { ok: true, value: true })
      assert.deepEqual(await api.verifyRelayEvent(eventJson, PUBKEY_B, event.kind), { ok: true, value: false })
      assert.deepEqual(await api.verifyRelayEvent(eventJson, PUBKEY_A, event.kind === 10050 ? 10002 : 10050), {
        ok: true,
        value: false,
      })
      for (const badEvent of [
        { ...event, created_at: createdAt + 1 },
        { ...event, sig: flipLastHexChar(event.sig) },
        { ...event, tags: [['r', 1]] },
      ]) {
        assert.deepEqual(await api.verifyRelayEvent(JSON.stringify(badEvent), PUBKEY_A, event.kind), { ok: true, value: false })
      }
    }
  })

  test('packs MDK recovery using the same recipient-only outer wrap as Welcome', async () => {
    fresh()
    await openVaultFor(WORDS_A, PUBKEY_A)
    const body = JSON.stringify({
      group_id: Array(16).fill(7),
      request_id: Array(32).fill(8),
      expires_at: 2_000_000_000,
      body: { type: 'request', device_key_hash: Array(32).fill(9) },
    })
    const tags = [['mdk_group_recovery', '1'], ['p', PUBKEY_B]]
    const rumor = makeUnsigned(PUBKEY_A, GROUP_RECOVERY_KIND, body, tags)
    const rumorJson = JSON.stringify(rumor)
    const wrongVersion = makeUnsigned(PUBKEY_A, GROUP_RECOVERY_KIND, body, [['mdk_group_recovery', '2'], tags[1]!])
    const wrongRecipient = makeUnsigned(PUBKEY_A, GROUP_RECOVERY_KIND, body, [tags[0]!, ['p', PUBKEY_A]])
    const duplicateRecipient = makeUnsigned(PUBKEY_A, GROUP_RECOVERY_KIND, body, [...tags, ['p', PUBKEY_B]])
    const foreignRumor = makeUnsigned(PUBKEY_B, GROUP_RECOVERY_KIND, body, tags)
    for (const invalid of [wrongVersion, wrongRecipient, duplicateRecipient, foreignRumor, { ...rumor, id: flipLastHexChar(rumor.id) }]) {
      assertFail(record(await api.wrapGroupRecovery(JSON.stringify(invalid), PUBKEY_B)), 'bad-input')
    }
    assertFail(record(await api.wrapWelcome(rumorJson, PUBKEY_B)), 'bad-input')
    const wrapped = record(await api.wrapGroupRecovery(rumorJson, PUBKEY_B))
    assert.ok(wrapped.ok)
    const wrap = JSON.parse(wrapped.value) as NostrEvent
    assert.equal(wrap.kind, GIFT_WRAP_KIND)
    assert.deepEqual(wrap.tags, [['p', PUBKEY_B]])
    assert.notEqual(wrap.pubkey, PUBKEY_A)
    assert.equal(verifyEvent(wrap), true)
    assertFail(record(await api.unwrapGift(wrapped.value)), 'invalid-gift')

    await api.vaultWipe()
    await openVaultFor(WORDS_B, PUBKEY_B)
    const opened = record(await api.unwrapGift(wrapped.value))
    assert.ok(opened.ok)
    assert.deepEqual(JSON.parse(opened.value), { rumor, seal_pubkey: PUBKEY_A, wrap_id: wrap.id })
    for (const invalid of [wrongVersion, wrongRecipient, duplicateRecipient, foreignRumor]) {
      const invalidWrap = await buildGiftWrap({ sealSignerKey: SECRET_BYTES_A, recipientPubkey: PUBKEY_B, rumor: invalid })
      assertFail(record(await api.unwrapGift(JSON.stringify(invalidWrap))), 'invalid-gift')
    }
  })

  test('wrapWelcome validates rumor and recipient, builds NIP-59 wrap, and B unwraps it after vaultWipe', async () => {
    fresh()
    await openVaultFor(WORDS_A, PUBKEY_A)

    const rumor = makeUnsigned(PUBKEY_A, WELCOME_KIND, 'welcome payload', [['e', 'a'.repeat(64)]])
    const wrongKind = makeUnsigned(PUBKEY_A, 1, 'not welcome')
    const foreignRumor = makeUnsigned(PUBKEY_B, WELCOME_KIND, 'foreign')
    const badIdRumor = { ...rumor, id: flipLastHexChar(rumor.id) }
    const sigRumor = { ...rumor, sig: '0'.repeat(128) }

    assertFail(record(await api.wrapWelcome(JSON.stringify(wrongKind), PUBKEY_B)), 'bad-input')
    assertFail(record(await api.wrapWelcome(JSON.stringify(foreignRumor), PUBKEY_B)), 'bad-input')
    assertFail(record(await api.wrapWelcome(JSON.stringify(badIdRumor), PUBKEY_B)), 'bad-input')
    assertFail(record(await api.wrapWelcome(JSON.stringify(sigRumor), PUBKEY_B)), 'bad-input')
    assertFail(record(await api.wrapWelcome(JSON.stringify(rumor), 'not-hex')), 'bad-input')
    assertFail(record(await api.wrapWelcome(JSON.stringify(rumor), PUBKEY_B.toUpperCase())), 'bad-input')
    assertFail(record(await api.wrapWelcome(JSON.stringify(rumor), '0'.repeat(64))), 'bad-input')
    assertFail(record(await api.wrapWelcome(JSON.stringify(rumor), 'f'.repeat(64))), 'bad-input')
    // x = 5 is not a valid x-coordinate on secp256k1
    assertFail(record(await api.wrapWelcome(JSON.stringify(rumor), `${'0'.repeat(63)}5`)), 'bad-input')

    const beforeS = Math.floor(Date.now() / 1000)
    const wrappedEnv = record(await api.wrapWelcome(JSON.stringify(rumor), PUBKEY_B))
    const afterS = Math.floor(Date.now() / 1000)
    assert.equal(wrappedEnv.ok, true)
    if (!wrappedEnv.ok) return

    const wrap = JSON.parse(wrappedEnv.value) as NostrEvent
    assert.equal(wrap.kind, GIFT_WRAP_KIND)
    assert.notEqual(wrap.pubkey, PUBKEY_A)
    assert.notEqual(wrap.pubkey, PUBKEY_B)
    assert.deepEqual(wrap.tags, [['p', PUBKEY_B]])
    assert.ok(wrap.created_at >= beforeS - MAX_TIMESTAMP_JITTER_S && wrap.created_at <= afterS)
    assert.equal(verifyEvent(wrap), true)

    // A is not the recipient, so A cannot unwrap the gift addressed to B
    assertFail(record(await api.unwrapGift(wrappedEnv.value)), 'invalid-gift')

    // After vaultWipe, no session exists -> not-allowed
    assert.deepEqual(await api.vaultWipe(), { ok: true, value: null })
    assertFail(record(await api.signEvent(JSON.stringify(makeUnsigned(PUBKEY_A, 1, 'after wipe')))), 'not-allowed')
    assertFail(record(await api.wrapWelcome(JSON.stringify(rumor), PUBKEY_B)), 'not-allowed')
    assertFail(record(await api.unwrapGift(wrappedEnv.value)), 'not-allowed')

    // Open vault for B and unwrap
    await openVaultFor(WORDS_B, PUBKEY_B)
    const unwrappedEnv = record(await api.unwrapGift(wrappedEnv.value))
    assert.equal(unwrappedEnv.ok, true)
    if (!unwrappedEnv.ok) return

    const unwrapped = JSON.parse(unwrappedEnv.value) as { rumor: UnsignedNostrEvent; seal_pubkey: string; wrap_id: string }
    assert.deepEqual(unwrapped.rumor, rumor)
    assert.equal(unwrapped.seal_pubkey, PUBKEY_A)
    assert.equal(unwrapped.wrap_id, wrap.id)
  })

  test('unwrapGift rejects bad inputs and tampered or malformed gifts', async () => {
    fresh()
    await openVaultFor(WORDS_B, PUBKEY_B)

    assertFail(record(await api.unwrapGift(42)), 'bad-input')
    assertFail(record(await api.unwrapGift('{')), 'bad-input')
    assertFail(record(await api.unwrapGift('[]')), 'bad-input')

    const rumor = makeUnsigned(PUBKEY_A, WELCOME_KIND, 'welcome')

    // Tampered seal signature
    const badSealWrap = await buildGiftWrap({
      sealSignerKey: SECRET_BYTES_A,
      recipientPubkey: PUBKEY_B,
      rumor,
      tamperSealSig: true,
    })
    assertFail(record(await api.unwrapGift(JSON.stringify(badSealWrap))), 'invalid-gift')

    // Tampered outer wrap signature
    const badOuterWrap = await buildGiftWrap({
      sealSignerKey: SECRET_BYTES_A,
      recipientPubkey: PUBKEY_B,
      rumor,
      tamperWrapSig: true,
    })
    assertFail(record(await api.unwrapGift(JSON.stringify(badOuterWrap))), 'invalid-gift')

    // Wrong outer kind
    const wrongKindWrap = await buildGiftWrap({
      sealSignerKey: SECRET_BYTES_A,
      recipientPubkey: PUBKEY_B,
      rumor,
      wrapKind: 1058,
    })
    assertFail(record(await api.unwrapGift(JSON.stringify(wrongKindWrap))), 'invalid-gift')

    // Two p tags
    const twoPTagsWrap = await buildGiftWrap({
      sealSignerKey: SECRET_BYTES_A,
      recipientPubkey: PUBKEY_B,
      rumor,
      wrapTags: [
        ['p', PUBKEY_B],
        ['p', PUBKEY_A],
      ],
    })
    assertFail(record(await api.unwrapGift(JSON.stringify(twoPTagsWrap))), 'invalid-gift')

    // Wrong seal kind
    const wrongSealKind = await buildGiftWrap({
      sealSignerKey: SECRET_BYTES_A,
      recipientPubkey: PUBKEY_B,
      rumor,
      sealKind: 14,
    })
    assertFail(record(await api.unwrapGift(JSON.stringify(wrongSealKind))), 'invalid-gift')

    // Rumor carrying a sig must be rejected
    const signedRumorWrap = await buildGiftWrap({
      sealSignerKey: SECRET_BYTES_A,
      recipientPubkey: PUBKEY_B,
      rumor: { ...rumor, sig: 'a'.repeat(128) },
    })
    assertFail(record(await api.unwrapGift(JSON.stringify(signedRumorWrap))), 'invalid-gift')

    // unwrapGift does not enforce rumor.pubkey === seal.pubkey or rumor.kind === 444
    const otherRumor = makeUnsigned(PUBKEY_B, 14, 'different author and kind')
    const validOtherWrap = await buildGiftWrap({
      sealSignerKey: SECRET_BYTES_A,
      recipientPubkey: PUBKEY_B,
      rumor: otherRumor,
    })
    const okOther = record(await api.unwrapGift(JSON.stringify(validOtherWrap)))
    assert.equal(okOther.ok, true)
    if (!okOther.ok) return
    const parsedOther = JSON.parse(okOther.value) as { rumor: UnsignedNostrEvent; seal_pubkey: string; wrap_id: string }
    assert.deepEqual(parsedOther.rumor, otherRumor)
    assert.equal(parsedOther.seal_pubkey, PUBKEY_A)
    assert.equal(parsedOther.wrap_id, validOtherWrap.id)
  })

  test('no envelope ever leaks secret keys in hex, uppercase hex, prefix, base64, or base64url', async () => {
    fresh()
    await openVaultFor(WORDS_A, PUBKEY_A)
    const signed = record(await api.signEvent(JSON.stringify(makeUnsigned(PUBKEY_A, 1, 'leak check'))))
    assert.equal(signed.ok, true)
    const wrapped = record(await api.wrapWelcome(JSON.stringify(makeUnsigned(PUBKEY_A, WELCOME_KIND, 'leak check')), PUBKEY_B))
    assert.equal(wrapped.ok, true)

    assert.ok(seenEnvelopes.length > 0)
    for (let i = 0; i < seenEnvelopes.length; i++) {
      assertNoSecretLeaks(seenEnvelopes[i]!, `envelope[${i}]`)
    }
  })

  test('verifyNostrEvent accepts valid kind/pubkey signatures and rejects mismatches or forged ids/sigs', async () => {
    const signerA = new PrivateKeySigner(SECRET_BYTES_A)
    const signed10002 = await signerA.signEvent({
      kind: 10002,
      created_at: 1767225600,
      tags: [['r', 'wss://relay.coinos.io']],
      content: '',
    })
    assert.deepEqual(await api.verifyNostrEvent(JSON.stringify(signed10002), PUBKEY_A, 10002), { ok: true, value: true })
    assert.deepEqual(await api.verifyNostrEvent(JSON.stringify(signed10002), PUBKEY_B, 10002), { ok: true, value: false })
    assert.deepEqual(await api.verifyNostrEvent(JSON.stringify(signed10002), PUBKEY_A, 10050), { ok: true, value: false })

    const tamperedSig = { ...signed10002, sig: flipLastHexChar(signed10002.sig) }
    assert.deepEqual(await api.verifyNostrEvent(JSON.stringify(tamperedSig), PUBKEY_A, 10002), { ok: true, value: false })

    const tamperedTag = { ...signed10002, tags: [['r', 'wss://evil.example']] }
    assert.deepEqual(await api.verifyNostrEvent(JSON.stringify(tamperedTag), PUBKEY_A, 10002), { ok: true, value: false })

    assertFail(await api.verifyNostrEvent('not-json', PUBKEY_A, 10002), 'bad-input')
    assertFail(await api.verifyNostrEvent(JSON.stringify(signed10002), PUBKEY_A, -1), 'bad-input')
  })
})
