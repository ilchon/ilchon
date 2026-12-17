/**
 * Pure signing and NIP-59 gift-wrap primitives for core_js.
 *
 * Every function receives the account secret key bytes directly from the caller and holds
 * no session or key state of its own. Errors throw plain codes without messages, keys,
 * mnemonics, or event payloads.
 */
import { schnorr } from '@noble/curves/secp256k1.js'
import { bytesToHex, hexToBytes } from '@noble/hashes/utils.js'
import { getEventHash, verifyEvent, type NostrEvent } from 'applesauce-core/helpers/event'
import { generateSecretKey, getPublicKey } from 'applesauce-core/helpers/keys'
import { PrivateKeySigner } from 'applesauce-signers'

export const WELCOME_KIND = 444
export const GROUP_RECOVERY_KIND = 1159
export const SEAL_KIND = 13
export const GIFT_WRAP_KIND = 1059
export const MAX_TIMESTAMP_JITTER_S = 172800

const HEX64 = /^[0-9a-f]{64}$/
const HEX128 = /^[0-9a-f]{128}$/

export interface UnsignedNostrEvent {
  id: string
  pubkey: string
  created_at: number
  kind: number
  tags: string[][]
  content: string
}

export interface UnwrappedGiftPayload {
  rumor: UnsignedNostrEvent
  seal_pubkey: string
  wrap_id: string
}

function isPlainRecord(value: unknown): value is Record<string, unknown> {
  return typeof value === 'object' && value !== null && !Array.isArray(value)
}

export function isStringTags(value: unknown): value is string[][] {
  return Array.isArray(value) && value.every((tag) => Array.isArray(tag) && tag.every((item) => typeof item === 'string'))
}

export function isValidCreatedAt(value: unknown): value is number {
  return typeof value === 'number' && Number.isSafeInteger(value) && value >= 0
}

function isValidKind(value: unknown): value is number {
  return typeof value === 'number' && Number.isInteger(value) && value >= 0 && value <= 65535
}

export function isHex64(value: unknown): value is string {
  return typeof value === 'string' && HEX64.test(value)
}

/** True when `value` is a 64-char lowercase hex string representing a valid secp256k1 x-only public key. */
export function isValidXOnlyPubkey(value: unknown): value is string {
  if (!isHex64(value)) return false
  try {
    schnorr.utils.lift_x(BigInt(`0x${value}`))
    return true
  } catch {
    return false
  }
}

/** Validates an unsigned event / rumor object (must not carry `sig`) and returns a clean copy, or null. */
export function parseUnsignedEvent(value: unknown): UnsignedNostrEvent | null {
  if (!isPlainRecord(value)) return null
  if (Object.hasOwn(value, 'sig')) return null
  if (!isHex64(value.id)) return null
  if (!isHex64(value.pubkey)) return null
  if (!isValidCreatedAt(value.created_at)) return null
  if (!isValidKind(value.kind)) return null
  if (!isStringTags(value.tags)) return null
  if (typeof value.content !== 'string') return null
  return {
    id: value.id,
    pubkey: value.pubkey,
    created_at: value.created_at,
    kind: value.kind,
    tags: value.tags.map((tag) => [...tag]),
    content: value.content,
  }
}

function parseSignedEvent(value: unknown): NostrEvent | null {
  if (!isPlainRecord(value)) return null
  if (!isHex64(value.id)) return null
  if (!isHex64(value.pubkey)) return null
  if (typeof value.sig !== 'string' || !HEX128.test(value.sig)) return null
  if (!isValidCreatedAt(value.created_at)) return null
  if (!isValidKind(value.kind)) return null
  if (!isStringTags(value.tags)) return null
  if (typeof value.content !== 'string') return null
  return {
    id: value.id,
    pubkey: value.pubkey,
    created_at: value.created_at,
    kind: value.kind,
    tags: value.tags.map((tag) => [...tag]),
    content: value.content,
    sig: value.sig,
  }
}

/** Verifies NIP-01 shape, expected author pubkey, expected kind, and Schnorr signature of a parsed event. */
export function verifySignedEvent(value: unknown, expectedPubkey: string, expectedKind: number): boolean {
  if (!isValidXOnlyPubkey(expectedPubkey) || !isValidKind(expectedKind)) return false
  const event = parseSignedEvent(value)
  if (!event || event.pubkey !== expectedPubkey || event.kind !== expectedKind) return false
  return verifyEvent(event)
}

export function isRelayListKind(kind: unknown): kind is 10002 | 10050 {
  return kind === 10002 || kind === 10050
}

export function isRelayEventKind(kind: unknown): kind is 10002 | 10050 | 30443 {
  return isRelayListKind(kind) || kind === 30443
}

/** Checks that `event` belongs to `expectedPubkey` and that its `id` matches the NIP-01 hash. */
export function checkUnsignedForSigner(event: UnsignedNostrEvent, expectedPubkey: string): boolean {
  if (event.pubkey !== expectedPubkey) return false
  return getEventHash(event) === event.id
}

function randomIntInclusive(max: number): number {
  const range = max + 1
  const limit = Math.floor(0x100000000 / range) * range
  const buf = new Uint32Array(1)
  let value: number
  do {
    crypto.getRandomValues(buf)
    value = buf[0]!
  } while (value >= limit)
  return value % range
}

function jitteredTimestamp(): number {
  const nowS = Math.floor(Date.now() / 1000)
  return Math.max(0, nowS - randomIntInclusive(MAX_TIMESTAMP_JITTER_S))
}

/**
 * Signs a validated unsigned event's `id` with `secretKey` (BIP-340 Schnorr) and returns
 * the 128-char lowercase hex signature.
 */
export function signUnsignedEvent(secretKey: Uint8Array, unsigned: UnsignedNostrEvent): string {
  const sig = bytesToHex(schnorr.sign(hexToBytes(unsigned.id), secretKey))
  if (!HEX128.test(sig)) {
    throw new Error('crypto-failed')
  }
  return sig
}

export function signRelayList(
  secretKey: Uint8Array,
  pubkey: string,
  kind: 10002 | 10050,
  tags: string[][],
  createdAt: number,
): NostrEvent {
  const template = { pubkey, kind, tags, content: '', created_at: createdAt }
  const unsigned = { ...template, id: getEventHash(template) }
  return { ...unsigned, sig: signUnsignedEvent(secretKey, unsigned) }
}

export function hasGroupRecoveryTags(rumor: UnsignedNostrEvent, recipient: string): boolean {
  const protocolTags = rumor.tags.filter((tag) => tag[0] === 'mdk_group_recovery')
  const recipientTags = rumor.tags.filter((tag) => tag[0] === 'p')
  const [protocol] = protocolTags
  const [address] = recipientTags
  return (
    protocolTags.length === 1 &&
    protocol?.length === 2 &&
    protocol[1] === '1' &&
    recipientTags.length === 1 &&
    address?.length === 2 &&
    address[1] === recipient
  )
}

/** Wraps a validated account rumor in a NIP-59 seal and recipient-only gift wrap. */
export async function wrapGiftRumor(secretKey: Uint8Array, rumor: UnsignedNostrEvent, recipient: string): Promise<NostrEvent> {
  const accountSigner = new PrivateKeySigner(secretKey)
  const sealContent = await accountSigner.nip44.encrypt(recipient, JSON.stringify(rumor))
  const seal = await accountSigner.signEvent({
    kind: SEAL_KIND,
    created_at: jitteredTimestamp(),
    tags: [],
    content: sealContent,
  })

  const ephemeralKey = generateSecretKey()
  try {
    const wrapSigner = new PrivateKeySigner(ephemeralKey)
    const wrapContent = await wrapSigner.nip44.encrypt(recipient, JSON.stringify(seal))
    return await wrapSigner.signEvent({
      kind: GIFT_WRAP_KIND,
      created_at: jitteredTimestamp(),
      tags: [['p', recipient]],
      content: wrapContent,
    })
  } finally {
    ephemeralKey.fill(0)
  }
}

/**
 * Verifies and decrypts a NIP-59 gift wrap (kind 1059) addressed to `secretKey`'s public key.
 * Throws Error('invalid-gift') on any verification, recipient, decryption, or shape failure.
 */
export async function unwrapGiftEvent(secretKey: Uint8Array, rawWrap: Record<string, unknown>): Promise<UnwrappedGiftPayload> {
  const myPubkey = getPublicKey(secretKey)
  const wrap = parseSignedEvent(rawWrap)
  if (!wrap || wrap.kind !== GIFT_WRAP_KIND) {
    throw new Error('invalid-gift')
  }
  const pTags = wrap.tags.filter((tag) => tag[0] === 'p')
  if (pTags.length !== 1 || pTags[0]![1] !== myPubkey) {
    throw new Error('invalid-gift')
  }
  if (!verifyEvent(wrap)) {
    throw new Error('invalid-gift')
  }

  const signer = new PrivateKeySigner(secretKey)
  let sealText: string
  try {
    sealText = await signer.nip44.decrypt(wrap.pubkey, wrap.content)
  } catch {
    throw new Error('invalid-gift')
  }

  let parsedSeal: unknown
  try {
    parsedSeal = JSON.parse(sealText)
  } catch {
    throw new Error('invalid-gift')
  }
  const seal = parseSignedEvent(parsedSeal)
  if (!seal || seal.kind !== SEAL_KIND || !verifyEvent(seal)) {
    throw new Error('invalid-gift')
  }

  let rumorText: string
  try {
    rumorText = await signer.nip44.decrypt(seal.pubkey, seal.content)
  } catch {
    throw new Error('invalid-gift')
  }

  let parsedRumor: unknown
  try {
    parsedRumor = JSON.parse(rumorText)
  } catch {
    throw new Error('invalid-gift')
  }
  const rumor = parseUnsignedEvent(parsedRumor)
  if (!rumor) {
    throw new Error('invalid-gift')
  }
  if (rumor.kind === GROUP_RECOVERY_KIND && (rumor.pubkey !== seal.pubkey || !hasGroupRecoveryTags(rumor, myPubkey))) {
    throw new Error('invalid-gift')
  }

  return {
    rumor,
    seal_pubkey: seal.pubkey,
    wrap_id: wrap.id,
  }
}
