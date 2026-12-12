/**
 * The NIP-44 side of my contact list: the list key and the sealed kind 30078 event.
 * Relay traffic lives with the callers: records.ts here, src/lib/marmot/list.ts in the
 * TypeScript app.
 *
 * - Kind 30078 (NIP-78), one tag ['d', listD], no app name anywhere.
 * - Signed by a separate list key, never by my account key:
 *     listSecret = HKDF-SHA256(ikm = my secret key, salt "ilchon", info "contact-list/v1", 32 bytes)
 *     listD      = hex(HKDF-SHA256(ikm = listSecret, salt "ilchon", info "contact-list/d", 16 bytes))
 *   so my public npub does not show when my list changes, and nobody without my
 *   secret key can pick ilchon lists out with a fixed `d`.
 * - Content: NIP-44 v2 from the list key to the list key itself (only I can read it).
 */
import { bytesToHex, hexToBytes, verifyEvent, type NostrEvent } from 'applesauce-core/helpers/event'
import { getPublicKey } from 'applesauce-core/helpers/keys'
import { PrivateKeySigner } from 'applesauce-signers'
import { secp256k1 } from '@noble/curves/secp256k1.js'
import { hkdf } from '@noble/hashes/hkdf.js'
import { sha256 } from '@noble/hashes/sha2.js'
import { utf8ToBytes } from '@noble/hashes/utils.js'

export const LIST_KIND = 30078
const SALT = utf8ToBytes('ilchon')
const INFO_KEY = utf8ToBytes('contact-list/v1')
const INFO_D = utf8ToBytes('contact-list/d')
const HEX64 = /^[0-9a-f]{64}$/

// Same rule as src/lib/marmot/keys.ts; kept here so core_js does not import from the app.
function secretKeyBytes(secretKeyHex: string): Uint8Array {
  if (typeof secretKeyHex !== 'string' || !HEX64.test(secretKeyHex)) throw new Error('secret key must be 64 lowercase hex characters')
  return hexToBytes(secretKeyHex)
}

/** The list key's secret, derived from my secret key. Throws Error('list-key') in the ~2^-128 case it is not a valid key. */
export function listSecretOf(secretKeyHex: string): Uint8Array {
  const secret = hkdf(sha256, secretKeyBytes(secretKeyHex), SALT, INFO_KEY, 32)
  if (!secp256k1.utils.isValidSecretKey(secret)) throw new Error('list-key')
  return secret
}

/** The list key's public key: the author of every copy of my list. */
export function listPubkeyOf(secretKeyHex: string): string {
  return getPublicKey(listSecretOf(secretKeyHex))
}

/** The `d` tag value of my list event (32 hex characters). */
export function listDOf(secretKeyHex: string): string {
  return bytesToHex(hkdf(sha256, listSecretOf(secretKeyHex), SALT, INFO_D, 16))
}

/** The query for my list: only the list key's kind 30078 with my `d`, newest one. */
export function listFilter(secretKeyHex: string): { kinds: number[]; authors: string[]; '#d': string[]; limit: number } {
  return { kinds: [LIST_KIND], authors: [listPubkeyOf(secretKeyHex)], '#d': [listDOf(secretKeyHex)], limit: 1 }
}

/** Encrypts `payload` to the list key itself and signs the kind 30078 event with it. */
export async function sealList(secretKeyHex: string, payload: string, createdAt: number): Promise<NostrEvent> {
  if (!Number.isSafeInteger(createdAt) || createdAt < 0) throw new Error('list created_at must be whole seconds')
  const signer = new PrivateKeySigner(listSecretOf(secretKeyHex))
  const pubkey = await signer.getPublicKey()
  const content = await signer.nip44.encrypt(pubkey, payload)
  return signer.signEvent({ kind: LIST_KIND, created_at: createdAt, tags: [['d', listDOf(secretKeyHex)]], content })
}

/** Checks that `event` is a validly signed kind 30078 event authored by my list key with my single `d` tag. */
export function listEventIsMine(secretKeyHex: string, event: unknown): event is NostrEvent {
  try {
    if (typeof event !== 'object' || event === null || Array.isArray(event)) return false
    const candidate = event as Partial<NostrEvent>
    const listPubkey = listPubkeyOf(secretKeyHex)
    if (candidate.kind !== LIST_KIND || candidate.pubkey !== listPubkey) return false
    if (typeof candidate.content !== 'string' || typeof candidate.id !== 'string' || typeof candidate.sig !== 'string') return false
    if (!Array.isArray(candidate.tags)) return false
    const d = candidate.tags.filter((tag) => Array.isArray(tag) && tag[0] === 'd')
    if (d.length !== 1 || d[0][1] !== listDOf(secretKeyHex)) return false
    return verifyEvent(candidate as NostrEvent)
  } catch {
    return false
  }
}

/**
 * The plaintext of one copy of my list, or null when it is not mine: wrong kind,
 * author other than my list key, a `d` other than mine, a bad signature, or content
 * my list key cannot decrypt.
 */
export async function openList(secretKeyHex: string, event: NostrEvent): Promise<string | null> {
  try {
    if (!listEventIsMine(secretKeyHex, event)) return null
    const signer = new PrivateKeySigner(listSecretOf(secretKeyHex))
    return await signer.nip44.decrypt(event.pubkey, event.content)
  } catch {
    return null
  }
}
