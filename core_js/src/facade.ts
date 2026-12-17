/**
 * The one door from Dart into core_js. Every async entry returns a plain envelope and never
 * throws or rejects: `{ok:true,value}` or `{ok:false,code}`. Codes are the closed set
 * in ERROR_CODES; a caught error never puts its message, an argument or an event
 * in the envelope. startGet and startCreate are synchronous: they return a ceremony
 * handle string and do not throw. A ceremony failure arrives as the envelope of the
 * vault call that consumes the handle.
 *
 * Arguments that are more than one value arrive as a JSON string, a lone byte string as
 * a Uint8Array (see README.md for the table of entries).
 */
import { bytesToHex, hexToBytes } from '@noble/hashes/utils.js'
import { base64urlnopad } from '@scure/base'
import { getPublicKey } from 'applesauce-core/helpers/keys'
import QRCode from 'qrcode'
import { verifyProfileEvent } from './nostr-profile'
import { cameraContext, cameraReason } from './qr/camera-reason'
import { newQrSession, type QrSession } from './qr/session'
import { normalizeWords, secretFromMnemonic, wordProblems } from './seed'
import {
  GROUP_RECOVERY_KIND,
  WELCOME_KIND,
  checkUnsignedForSigner,
  hasGroupRecoveryTags,
  isHex64,
  isRelayEventKind,
  isRelayListKind,
  isStringTags,
  isValidCreatedAt,
  isValidXOnlyPubkey,
  parseUnsignedEvent,
  signRelayList,
  signUnsignedEvent,
  unwrapGiftEvent,
  verifySignedEvent,
  wrapGiftRumor,
} from './signer'
import { createProfileStorage, rawOf, type FacadeStorage, type PasskeyMaterial, type ProfileStorageOptions, type RawOp } from './store'
import { indexedDbBackend, type MetaKey, type StoreBackend } from './store/backend'
import type { LockChoice, Tables } from './store/types'
import {
  MAX_FUTURE_SECONDS,
  RecordError,
  fetchRecordBody,
  fetchRelayRecords,
  openBackupFile as openSealedBackupFile,
  parsePublishTargets,
  prepareRecordPayload,
  publishRelayRecords,
  sealBackupFile,
  type ListRelayUrl,
} from './records'

export const API_VERSION = 1

export const ERROR_CODES = [
  'bad-input',
  'load-failed',
  'storage-unavailable',
  'storage-quota',
  'storage-damaged',
  'storage-format',
  'reloadRequired',
  'reset-failed',
  'identity-exists',
  'not-allowed',
  'invalid-choice',
  'weak-pin',
  'wrong-pin',
  'pin-wait',
  'passkey-cancelled',
  'passkey-confirm',
  'prf-unsupported',
  'corrupt',
  'network',
  'record-too-large',
  'stale-record',
  'crypto-failed',
  'invalid-gift',
  'camera-denied',
  'camera-cancelled',
  'camera-unavailable',
] as const
export type ErrorCode = (typeof ERROR_CODES)[number]

export type Envelope<T> = { ok: true; value: T } | { ok: false; code: ErrorCode }

/** An error that already carries the code its caller should see. */
export class CoreError extends Error {
  constructor(readonly code: ErrorCode) {
    super(code)
  }
}

const KNOWN: ReadonlySet<string> = new Set(ERROR_CODES)

export function ok<T>(value: T): Envelope<T> {
  return { ok: true, value }
}

export function fail(code: ErrorCode): Envelope<never> {
  return { ok: false, code }
}

/** Runs `work` and turns anything it throws into a failure envelope; `fallback` is the code for an error with no code of its own. */
export async function guarded<T>(fallback: ErrorCode, work: () => T | Promise<T>): Promise<Envelope<T>> {
  try {
    return ok(await work())
  } catch (error) {
    return fail(codeOf(error, fallback))
  }
}

function guardedSync<T>(fallback: ErrorCode, work: () => T): Envelope<T> {
  try {
    return ok(work())
  } catch (error) {
    return fail(codeOf(error, fallback))
  }
}

function codeOf(error: unknown, fallback: ErrorCode): ErrorCode {
  const code = error instanceof CoreError ? error.code : undefined
  return code !== undefined && KNOWN.has(code) ? code : fallback
}

export type QrEvent = { kind: 'qr'; value: string }
export type Listener = (event: QrEvent) => void

const listeners = new Set<Listener>()
const identities = new Map<string, string>()
let qr: QrSession | null = null

function emit(event: QrEvent, session: QrSession): void {
  for (const listener of [...listeners]) {
    // The loop walks a snapshot, but an unsubscription or camera stop that already ended
    // must still cut this event off: re-check both on every turn.
    if (qr !== session) return
    if (!listeners.has(listener)) continue
    try {
      listener(event)
    } catch {
      // One failing listener must not stop the others or the camera.
    }
  }
}

function randomHandle(): string {
  const bytes = crypto.getRandomValues(new Uint8Array(16))
  return Array.from(bytes, (b) => b.toString(16).padStart(2, '0')).join('')
}

// Keep the released web profile separate from the TypeScript stores.
const DB_NAME = 'ilchon-dart-1'
const NAMESPACE = 'ilchon:core'
const FORMAT = 1

function openStorage(backend: StoreBackend, noLock?: ProfileStorageOptions['noLock']): FacadeStorage {
  return createProfileStorage({
    backend,
    namespace: NAMESPACE,
    format: FORMAT,
    ...(noLock ? { noLock } : {}),
  })
}

let storage = openStorage(
  indexedDbBackend(DB_NAME, () => {
    if (typeof location !== 'undefined') location.reload()
  }),
)

type Session = { handle: string; raw: ReturnType<typeof rawOf> }
let current: Session | null = null
type RecordSessionState = { answered: Set<ListRelayUrl>; newestCreatedAt: number | null }
const recordSessions = new WeakMap<Session, RecordSessionState>()

function maxCreatedAt(a: number | null, b: number | null): number | null {
  if (a === null) return b
  if (b === null) return a
  return Math.max(a, b)
}

function rethrowRecordError(error: unknown): never {
  if (error instanceof RecordError) throw new CoreError(error.code)
  throw error
}

type Ceremony = { kind: 'get'; job: Promise<CryptoKey> } | { kind: 'create'; job: Promise<PasskeyMaterial> }
const ceremonies = new Map<string, Ceremony>()

/**
 * Test-only. Points the facade at `backend` and drops the session.
 * `noLock` is how a Node test opens a `{kind:"none"}` vault; the shipped call does not pass it.
 * Not a field of `api`.
 */
export function useTestBackend(backend: StoreBackend, noLock?: ProfileStorageOptions['noLock']): void {
  storage = openStorage(backend, noLock)
  current = null
  ceremonies.clear()
}

function toCore(error: unknown, fallback: ErrorCode): CoreError {
  if (error instanceof CoreError) return error
  const name = typeof error === 'object' && error !== null && 'name' in error ? String((error as { name: unknown }).name) : ''
  if (name === 'QuotaExceededError') return new CoreError('storage-quota')
  const message = error instanceof Error ? error.message : ''
  // The vault names a platform failure that is not one of the boundary codes.
  if (message === 'passkey-failed') return new CoreError('prf-unsupported')
  if (KNOWN.has(message)) return new CoreError(message as ErrorCode)
  return new CoreError(fallback)
}

async function storeCall<T>(fallback: ErrorCode, work: () => Promise<T>): Promise<T> {
  try {
    return await work()
  } catch (error) {
    throw toCore(error, fallback)
  }
}

function useSession(table: unknown): Session {
  if (typeof table !== 'string' || table === '') throw new CoreError('bad-input')
  if (!current || current.handle !== table) throw new CoreError('storage-unavailable')
  return current
}

function adopt(tables: Tables): string {
  const handle = randomHandle()
  current = { handle, raw: rawOf(tables) }
  return handle
}

function webauthnAvailable(): boolean {
  if (typeof navigator === 'undefined' || navigator.credentials == null) return false
  return typeof navigator.credentials.create === 'function' && typeof navigator.credentials.get === 'function'
}

/** Keeps a rejection from becoming unhandled when the vault call has not consumed the ceremony yet. */
function hold<T>(job: Promise<T>): Promise<T> {
  job.catch(() => {})
  return job
}

function startCeremony(kind: 'get' | 'create'): string {
  const handle = randomHandle()
  // One promise type per branch. A union of the two promises makes Promise.reject infer the wrong type.
  if (kind === 'get') {
    let job: Promise<CryptoKey>
    try {
      job = webauthnAvailable() ? storage.beginGet() : Promise.reject(new CoreError('prf-unsupported'))
    } catch (error) {
      job = Promise.reject(toCore(error, 'prf-unsupported'))
    }
    ceremonies.set(handle, { kind, job: hold(job) })
    return handle
  }
  let job: Promise<PasskeyMaterial>
  try {
    job = webauthnAvailable() ? storage.beginCreate() : Promise.reject(new CoreError('prf-unsupported'))
  } catch (error) {
    job = Promise.reject(toCore(error, 'prf-unsupported'))
  }
  ceremonies.set(handle, { kind, job: hold(job) })
  return handle
}

function takeGet(handle: string): Promise<CryptoKey> {
  const ceremony = ceremonies.get(handle)
  if (!ceremony || ceremony.kind !== 'get') throw new CoreError('invalid-choice')
  ceremonies.delete(handle)
  return ceremony.job
}

function takeCreate(handle: string): Promise<PasskeyMaterial> {
  const ceremony = ceremonies.get(handle)
  if (!ceremony || ceremony.kind !== 'create') throw new CoreError('invalid-choice')
  ceremonies.delete(handle)
  return ceremony.job
}

type Choice = { kind: 'pin'; pin: string } | { kind: 'passkey'; ceremony: string } | { kind: 'none' }

function parseJson(value: unknown): unknown {
  const text = requireString(value)
  try {
    return JSON.parse(text)
  } catch {
    throw new CoreError('bad-input')
  }
}

function isRecord(value: unknown): value is Record<string, unknown> {
  return typeof value === 'object' && value !== null && !Array.isArray(value)
}

function decodeB64(value: string): Uint8Array {
  try {
    return base64urlnopad.decode(value)
  } catch {
    throw new CoreError('bad-input')
  }
}

function parseOp(value: unknown): RawOp {
  if (!isRecord(value)) throw new CoreError('bad-input')
  if (value.op === 'put') {
    if (typeof value.key !== 'string' || typeof value.value !== 'string') throw new CoreError('bad-input')
    return { op: 'put', key: value.key, value: decodeB64(value.value) }
  }
  if (value.op === 'del') {
    if (typeof value.key !== 'string') throw new CoreError('bad-input')
    return { op: 'del', key: value.key }
  }
  if (value.op === 'delPrefix') {
    if (typeof value.prefix !== 'string') throw new CoreError('bad-input')
    return { op: 'delPrefix', prefix: value.prefix }
  }
  throw new CoreError('bad-input')
}

function parseOps(value: unknown): RawOp[] {
  const body = parseJson(value)
  if (!Array.isArray(body)) throw new CoreError('bad-input')
  return body.map(parseOp)
}

function parseBatch(value: unknown): { ops: RawOp[]; expect: Uint8Array | null } {
  const body = parseJson(value)
  if (!isRecord(body) || !Array.isArray(body.ops)) throw new CoreError('bad-input')
  const ops = body.ops.map(parseOp)
  if (body.expect === null || body.expect === undefined) return { ops, expect: null }
  if (typeof body.expect !== 'string') throw new CoreError('bad-input')
  return { ops, expect: decodeB64(body.expect) }
}

function metaKey(name: unknown): MetaKey {
  if (name === 'schema' || name === 'snapshot' || name === 'replaced') return `meta:${name}`
  throw new CoreError('bad-input')
}

function snapshotJson(entries: Array<[string, Uint8Array]>): string {
  return JSON.stringify(Object.fromEntries(entries.map(([key, bytes]) => [key, base64urlnopad.encode(bytes)])))
}

function readSnapshotEntries(entriesJson: unknown): Array<[string, Uint8Array]> {
  try {
    const input = typeof entriesJson === 'string' ? JSON.parse(entriesJson) as unknown : null
    if (typeof input !== 'object' || input === null || Array.isArray(input)) throw new Error()
    return Object.entries(input).map(([key, bytes]) => [key, base64urlnopad.decode(bytes as string)])
  } catch {
    throw new CoreError('storage-damaged')
  }
}

function readSnapshotNames(namesJson: unknown): string[] {
  try {
    const names = typeof namesJson === 'string' ? JSON.parse(namesJson) as unknown : null
    if (Array.isArray(names) && names.every((name) => typeof name === 'string')) return names
  } catch {
    // Invalid input has the same response as a value of the wrong shape.
  }
  throw new CoreError('bad-input')
}

function parseChoice(value: unknown): Choice {
  const body = parseJson(value)
  if (!isRecord(body)) throw new CoreError('bad-input')
  if (body.kind === 'none') return { kind: 'none' }
  if (body.kind === 'pin') {
    if (typeof body.pin !== 'string') throw new CoreError('bad-input')
    return { kind: 'pin', pin: body.pin }
  }
  if (body.kind === 'passkey') {
    if (typeof body.ceremony !== 'string' || body.ceremony === '') throw new CoreError('bad-input')
    return { kind: 'passkey', ceremony: body.ceremony }
  }
  throw new CoreError('invalid-choice')
}

function toLock(choice: Choice): LockChoice {
  if (choice.kind === 'pin') return { method: 'pin', pin: choice.pin }
  if (choice.kind === 'passkey') return { method: 'passkey' }
  return { method: 'none' }
}

/** A ceremony that already failed is this call's envelope, including one that finished before the call. */
async function consumeGet(handle: string): Promise<void> {
  try {
    storage.armGet(Promise.resolve(await takeGet(handle)))
  } catch (error) {
    throw toCore(error, 'prf-unsupported')
  }
}

async function consumeCreate(handle: string): Promise<void> {
  try {
    storage.armCreate(Promise.resolve(await takeCreate(handle)))
  } catch (error) {
    throw toCore(error, 'prf-unsupported')
  }
}

function requireString(value: unknown): string {
  if (typeof value !== 'string') throw new CoreError('bad-input')
  return value
}

const utf8Decoder = new TextDecoder('utf-8', { fatal: true })

/** Reads `id:record` from the unlocked session, derives the secret key bytes for one call, and wipes them afterwards. */
async function withAccountKey<T>(work: (secret: Uint8Array, pubkey: string) => T | Promise<T>): Promise<T> {
  const session = current
  if (!session) throw new CoreError('not-allowed')
  let bytes: Uint8Array | null
  try {
    bytes = await session.raw.get('id:record')
  } catch {
    throw new CoreError('crypto-failed')
  }
  if (bytes === null) throw new CoreError('not-allowed')
  let record: unknown
  try {
    record = JSON.parse(utf8Decoder.decode(bytes))
  } catch {
    throw new CoreError('crypto-failed')
  }
  if (!isRecord(record) || typeof record.words !== 'string' || !isHex64(record.pubkey)) {
    throw new CoreError('crypto-failed')
  }
  let secret: Uint8Array
  try {
    secret = hexToBytes(secretFromMnemonic(normalizeWords(record.words)))
  } catch {
    throw new CoreError('crypto-failed')
  }
  try {
    const pubkey = getPublicKey(secret)
    if (pubkey !== record.pubkey) throw new CoreError('crypto-failed')
    return await work(secret, pubkey)
  } finally {
    secret.fill(0)
  }
}

function wrapAccountRumor(rumor: unknown, recipient: unknown, kind: typeof WELCOME_KIND | typeof GROUP_RECOVERY_KIND) {
  return guarded('crypto-failed', () => {
    const parsed = parseUnsignedEvent(parseJson(rumor))
    if (!parsed || parsed.kind !== kind || !isValidXOnlyPubkey(recipient)) throw new CoreError('bad-input')
    if (kind === GROUP_RECOVERY_KIND && !hasGroupRecoveryTags(parsed, recipient)) throw new CoreError('bad-input')
    return withAccountKey(async (secret, pubkey) => {
      if (!checkUnsignedForSigner(parsed, pubkey)) throw new CoreError('bad-input')
      return JSON.stringify(await wrapGiftRumor(secret, parsed, recipient))
    })
  })
}

/** Maps the camera reasons of camera-reason.ts onto the three camera codes of the boundary. */
function cameraCode(reason: ReturnType<typeof cameraReason>): ErrorCode {
  if (reason === 'Camera permission denied') return 'camera-denied'
  if (reason === 'Camera permission dismissed') return 'camera-cancelled'
  return 'camera-unavailable'
}

export const api = {
  apiVersion: API_VERSION,

  /** `kind` is "qr". Returns a function that stops this callback; calling it twice is harmless. */
  subscribe(kind: unknown, cb: unknown): Envelope<() => void> {
    return guardedSync('bad-input', () => {
      if (kind !== 'qr' || typeof cb !== 'function') throw new CoreError('bad-input')
      const listener = cb as Listener
      listeners.add(listener)
      return () => {
        listeners.delete(listener)
      }
    })
  },

  /** 12 words in, `{handle,pubkey}` as JSON out. The secret key stays inside core_js behind `handle`. */
  deriveIdentity(mnemonic: unknown): Promise<Envelope<string>> {
    return guarded('crypto-failed', () => {
      const words = requireString(mnemonic)
      const { count, unknown } = wordProblems(words)
      if (count !== 12 || unknown.length > 0) throw new CoreError('bad-input')
      let secret: string
      try {
        secret = secretFromMnemonic(normalizeWords(words))
      } catch {
        throw new CoreError('bad-input')
      }
      const pubkey = getPublicKey(hexToBytes(secret))
      const handle = randomHandle()
      identities.set(handle, secret)
      return JSON.stringify({ handle, pubkey })
    })
  },

  forgetIdentity(handle: unknown): Promise<Envelope<null>> {
    return guarded('bad-input', () => {
      if (!identities.delete(requireString(handle))) throw new CoreError('bad-input')
      return null
    })
  },

  /** `event` is a kind 0 Nostr event as JSON. A wrong author, hash or signature is `ok(false)`, not a failure. */
  verifyNostrProfile(event: unknown, expectedPubkey: unknown): Promise<Envelope<boolean>> {
    return guarded('bad-input', () => {
      const text = requireString(event)
      const pubkey = requireString(expectedPubkey)
      let parsed: unknown
      try {
        parsed = JSON.parse(text)
      } catch {
        throw new CoreError('bad-input')
      }
      if (typeof parsed !== 'object' || parsed === null || Array.isArray(parsed)) throw new CoreError('bad-input')
      return verifyProfileEvent(parsed as Record<string, unknown>, pubkey)
    })
  },

  /** `event` is a signed Nostr event as JSON. A wrong author, kind, hash or signature is `ok(false)`, not a failure. */
  verifyNostrEvent(event: unknown, expectedPubkey: unknown, expectedKind: unknown): Promise<Envelope<boolean>> {
    return guarded('bad-input', () => {
      const text = requireString(event)
      const pubkey = requireString(expectedPubkey)
      if (typeof expectedKind !== 'number' || !Number.isSafeInteger(expectedKind) || expectedKind < 0 || expectedKind > 65535) {
        throw new CoreError('bad-input')
      }
      let parsed: unknown
      try {
        parsed = JSON.parse(text)
      } catch {
        throw new CoreError('bad-input')
      }
      if (typeof parsed !== 'object' || parsed === null || Array.isArray(parsed)) throw new CoreError('bad-input')
      return verifySignedEvent(parsed, pubkey, expectedKind)
    })
  },

  /** Verifies relay-list and KeyPackage events against the requested author and kind. */
  verifyRelayEvent(event: unknown, expectedPubkey: unknown, expectedKind: unknown): Promise<Envelope<boolean>> {
    return guarded('bad-input', () => {
      if (!isHex64(expectedPubkey) || !isRelayEventKind(expectedKind)) throw new CoreError('bad-input')
      return verifySignedEvent(parseJson(event), expectedPubkey, expectedKind)
    })
  },

  /** Starts the camera on the `<video>` with this id; each new text arrives through subscribe("qr"). */
  qrStart(videoElementId: unknown): Promise<Envelope<null>> {
    return guarded('camera-unavailable', async () => {
      const id = requireString(videoElementId)
      const video = typeof document === 'undefined' ? null : document.getElementById(id)
      if (!(video instanceof HTMLVideoElement)) throw new CoreError('bad-input')
      qr?.stop()
      const session = newQrSession(video, (value) => {
        if (qr === session) emit({ kind: 'qr', value }, session)
      })
      qr = session
      try {
        await session.start()
      } catch (error) {
        if (qr === session) qr = null
        session.stop()
        throw new CoreError(cameraCode(cameraReason(error, await cameraContext())))
      }
      return null
    })
  },

  /** The QR modules of `text` as JSON `{size, rows}`: one string of "0" and "1" per row, "1" for a dark module. */
  qrModules(text: unknown): Envelope<string> {
    return guardedSync('bad-input', () => {
      const { modules } = QRCode.create(requireString(text), { errorCorrectionLevel: 'M' })
      const size = modules.size
      const rows: string[] = []
      for (let y = 0; y < size; y++) {
        let row = ''
        for (let x = 0; x < size; x++) row += modules.get(y, x) ? '1' : '0'
        rows.push(row)
      }
      return JSON.stringify({ size, rows })
    })
  },

  /** Bytes stored under `key`, or null. `table` is the session handle from vaultCreate or vaultUnlock. */
  kvGet(table: unknown, key: unknown): Promise<Envelope<Uint8Array | null>> {
    return guarded('storage-unavailable', async () => {
      const session = useSession(table)
      if (typeof key !== 'string') throw new CoreError('bad-input')
      return storeCall('storage-unavailable', () => session.raw.get(key))
    })
  },

  /** JSON array of names that start with `prefix`, in UTF-16 code unit order. An empty prefix is every name. */
  kvKeys(table: unknown, prefix: unknown): Promise<Envelope<string>> {
    return guarded('storage-unavailable', async () => {
      const session = useSession(table)
      if (typeof prefix !== 'string') throw new CoreError('bad-input')
      const names = await storeCall('storage-unavailable', () => session.raw.keys())
      const picked = prefix === '' ? names : names.filter((name) => name.startsWith(prefix))
      return JSON.stringify(picked)
    })
  },

  /** Atomic batch. `batch` is JSON `{ops, expect}`; `expect` is plaintext base64url of `mdk/wtoken`, or null. */
  kvWrite(table: unknown, batch: unknown): Promise<Envelope<null>> {
    return guarded('storage-unavailable', async () => {
      const session = useSession(table)
      const parsed = parseBatch(batch)
      await storeCall('storage-unavailable', () => session.raw.write(parsed.ops, parsed.expect))
      return null
    })
  },

  /** Closes the session now: the data key and every identity handle are dropped, and this handle, and every older one, fails with storage-unavailable. */
  vaultLock(table: unknown): Promise<Envelope<null>> {
    return guarded('storage-unavailable', async () => {
      useSession(table)
      current = null
      identities.clear()
      storage.lock()
      return null
    })
  },

  /** Plain meta entry `schema`, `snapshot` or `replaced`, or null. Readable while locked, no handle. */
  metaGet(name: unknown): Promise<Envelope<Uint8Array | null>> {
    return guarded('storage-unavailable', async () => {
      const key = metaKey(name)
      return storeCall('storage-unavailable', async () => (await storage.readMeta(key)) ?? null)
    })
  },

  /** Whether encrypted records exist, without opening the store or returning names. */
  metaHasData(): Promise<Envelope<boolean>> {
    return guarded('storage-unavailable', () => storeCall('storage-unavailable', () => storage.hasData()))
  },

  /** Only the boolean replacement marker leaves the session. */
  metaMarkReplaced(): Promise<Envelope<null>> {
    return guarded('storage-unavailable', async () => {
      if (!current) throw new CoreError('storage-unavailable')
      await storeCall('storage-unavailable', () => storage.writeMeta('meta:replaced', new TextEncoder().encode('true')))
      return null
    })
  },

  /** With the open vault, copies stored ciphertext under its encrypted entry names. */
  metaCaptureSnapshot(namesJson: unknown): Promise<Envelope<string>> {
    return guarded('storage-unavailable', async () => {
      const session = current
      if (!session) throw new CoreError('storage-unavailable')
      const names = readSnapshotNames(namesJson)
      return snapshotJson(await storeCall('storage-unavailable', () => session.raw.capture(names)))
    })
  },

  /** Authenticates and opens a previously captured copy inside the open vault session. */
  metaOpenSnapshot(entriesJson: unknown): Promise<Envelope<string>> {
    return guarded('storage-unavailable', async () => {
      const session = current
      if (!session) throw new CoreError('storage-unavailable')
      const entries = readSnapshotEntries(entriesJson)
      return snapshotJson(await storeCall('storage-unavailable', () => session.raw.openCopy(entries)))
    })
  },

  metaRestoreSnapshot(entriesJson: unknown, addedJson: unknown, schema: unknown): Promise<Envelope<null>> {
    return guarded('storage-unavailable', async () => {
      const session = current
      if (!session) throw new CoreError('storage-unavailable')
      if (!(schema instanceof Uint8Array)) throw new CoreError('bad-input')
      const entries = readSnapshotEntries(entriesJson)
      const added = readSnapshotNames(addedJson)
      await storeCall('storage-unavailable', () => session.raw.restoreCopy(entries, added, schema))
      return null
    })
  },

  /** Replaces the old-ciphertext snapshot. With no room the old snapshot stays and the code is storage-quota. */
  metaPutSnapshot(bytes: unknown): Promise<Envelope<null>> {
    return guarded('storage-unavailable', async () => {
      if (!(bytes instanceof Uint8Array)) throw new CoreError('bad-input')
      await storeCall('storage-unavailable', () => storage.writeMeta('meta:snapshot', bytes))
      return null
    })
  },

  metaDeleteSnapshot(): Promise<Envelope<null>> {
    return guarded('storage-unavailable', async () => {
      await storeCall('storage-unavailable', () => storage.writeMeta('meta:snapshot', null))
      return null
    })
  },

  /**
   * One transaction: the `ops` (JSON array, as in kvWrite) and `meta:schema` = `schema` both land or neither does.
   * Needs the open session; locked is storage-unavailable.
   */
  metaMigrate(ops: unknown, schema: unknown): Promise<Envelope<null>> {
    return guarded('storage-unavailable', async () => {
      const parsed = parseOps(ops)
      if (!(schema instanceof Uint8Array)) throw new CoreError('bad-input')
      const session = current
      if (!session) throw new CoreError('storage-unavailable')
      await storeCall('storage-unavailable', () => session.raw.write(parsed, null, [{ key: 'meta:schema', value: schema }]))
      return null
    })
  },

  /** JSON `{choice:{kind}, waitUntil}`, or null when no vault exists. Kind only: no PIN and no credential. */
  vaultStatus(): Promise<Envelope<string | null>> {
    return guarded('storage-unavailable', async () => {
      const status = await storeCall('storage-unavailable', () => storage.status())
      if (!status) return null
      return JSON.stringify({ choice: { kind: status.method }, waitUntil: status.waitUntil })
    })
  },

  vaultPasskeySupported(): Promise<Envelope<boolean>> {
    return guarded('storage-unavailable', () => storeCall('storage-unavailable', () => storage.passkeySupported()))
  },

  /** `initial` is the same ops array as a batch, stored atomically with the new vault. Returns a session handle. */
  vaultCreate(choice: unknown, initial: unknown, schema?: unknown): Promise<Envelope<string>> {
    return guarded('storage-unavailable', async () => {
      const parsed = parseChoice(choice)
      const ops = parseOps(initial)
      if (schema !== undefined && !(schema instanceof Uint8Array)) throw new CoreError('bad-input')
      if (parsed.kind === 'passkey') await consumeCreate(parsed.ceremony)
      if (schema instanceof Uint8Array) {
        const tables = await storeCall('storage-unavailable', () => storage.createRaw(toLock(parsed), ops, schema))
        return adopt(tables)
      }
      const tables = await storeCall('storage-unavailable', () =>
        storage.create(toLock(parsed), async (opened) => {
          if (ops.length > 0) await rawOf(opened).write(ops, null)
        }),
      )
      return adopt(tables)
    })
  },

  vaultUnlock(proof: unknown): Promise<Envelope<string>> {
    return guarded('storage-unavailable', async () => {
      const parsed = parseChoice(proof)
      if (parsed.kind === 'passkey') await consumeGet(parsed.ceremony)
      const tables = await storeCall('storage-unavailable', () => storage.unlock(toLock(parsed)))
      return adopt(tables)
    })
  },

  vaultVerify(proof: unknown): Promise<Envelope<null>> {
    return guarded('storage-unavailable', async () => {
      const parsed = parseChoice(proof)
      if (parsed.kind === 'passkey') await consumeGet(parsed.ceremony)
      await storeCall('storage-unavailable', () => storage.verify(toLock(parsed)))
      return null
    })
  },

  /** Wraps the same data key again. The session handle stays valid. */
  vaultRelock(choice: unknown): Promise<Envelope<null>> {
    return guarded('storage-unavailable', async () => {
      const parsed = parseChoice(choice)
      if (parsed.kind === 'passkey') await consumeCreate(parsed.ceremony)
      await storeCall('storage-unavailable', () => storage.relock(toLock(parsed)))
      return null
    })
  },

  /** Deletes the vault, its keys and the session. An old handle then fails with storage-unavailable. */
  vaultWipe(): Promise<Envelope<null>> {
    return guarded('reset-failed', async () => {
      current = null
      identities.clear()
      await storeCall('reset-failed', () => storage.wipe())
      return null
    })
  },

  /** Starts WebAuthn get() now and returns a one-time handle. The failure arrives when a vault call consumes it. */
  startGet(): string {
    return startCeremony('get')
  },

  /** Starts WebAuthn create() now and returns a one-time handle. Consumed by vaultCreate or vaultRelock. */
  startCreate(): string {
    return startCeremony('create')
  },

  /** Signs an unsigned Nostr event for the unlocked account and returns its 128-hex Schnorr signature. */
  signEvent(unsigned: unknown): Promise<Envelope<string>> {
    return guarded('crypto-failed', async () => {
      const parsed = parseUnsignedEvent(parseJson(unsigned))
      if (!parsed) throw new CoreError('bad-input')
      return withAccountKey((secret, pubkey) => {
        if (!checkUnsignedForSigner(parsed, pubkey)) throw new CoreError('bad-input')
        return signUnsignedEvent(secret, parsed)
      })
    })
  },

  /** Builds and signs a kind 10002 or 10050 relay list for the unlocked account. */
  signRelayList(kind: unknown, tagsJson: unknown, createdAt: unknown): Promise<Envelope<string>> {
    return guarded('crypto-failed', () => {
      const tags = parseJson(tagsJson)
      if (!isRelayListKind(kind) || !isStringTags(tags) || !isValidCreatedAt(createdAt)) throw new CoreError('bad-input')
      return withAccountKey((secret, pubkey) => JSON.stringify(signRelayList(secret, pubkey, kind, tags, createdAt)))
    })
  },

  fetchRecords(): Promise<Envelope<string>> {
    return guarded('crypto-failed', () =>
      withAccountKey(async (secret) => {
        const session = current
        const result = await fetchRelayRecords(bytesToHex(secret))
        if (session && current === session) {
          // A publish accepted while this fetch was in flight may be newer than what the relays returned.
          const previous = recordSessions.get(session)?.newestCreatedAt ?? null
          recordSessions.set(session, {
            answered: result.answered,
            newestCreatedAt: maxCreatedAt(previous, result.newestCreatedAt),
          })
        }
        return JSON.stringify(result.entries)
      }),
    )
  },

  fetchRecordsFor(handle: unknown): Promise<Envelope<string>> {
    return guarded('network', async () => {
      const secretHex = identities.get(requireString(handle))
      if (!secretHex) throw new CoreError('bad-input')
      try {
        const body = await fetchRecordBody(secretHex)
        return JSON.stringify({ body })
      } catch (error) {
        rethrowRecordError(error)
      }
    })
  },

  publishRecords(payload: unknown, createdAt: unknown, to: unknown): Promise<Envelope<string>> {
    return guarded('crypto-failed', async () => {
      const rawBytes = decodeB64(requireString(payload))
      let plaintext: string
      let targets: ListRelayUrl[]
      try {
        plaintext = prepareRecordPayload(rawBytes)
        if (typeof createdAt !== 'number' || !Number.isSafeInteger(createdAt) || createdAt < 0) {
          throw new CoreError('bad-input')
        }
        targets = parsePublishTargets(parseJson(to))
      } catch (error) {
        rethrowRecordError(error)
      }
      return withAccountKey(async (secret) => {
        const session = current
        if (!session) throw new CoreError('not-allowed')
        const state = recordSessions.get(session)
        if (!state || targets.some((url) => !state.answered.has(url))) {
          throw new CoreError('bad-input')
        }
        const nowSeconds = Math.floor(Date.now() / 1000)
        if (
          (state.newestCreatedAt !== null && createdAt <= state.newestCreatedAt) ||
          createdAt > nowSeconds + MAX_FUTURE_SECONDS
        ) {
          throw new CoreError('stale-record')
        }
        const accepted = await publishRelayRecords(bytesToHex(secret), plaintext, createdAt, targets)
        // Re-read the state: a fetch that finished during the publish replaces the session's entry.
        const latest = recordSessions.get(session)
        if (accepted.length > 0 && current === session && latest) {
          latest.newestCreatedAt = maxCreatedAt(latest.newestCreatedAt, createdAt)
        }
        return JSON.stringify(accepted)
      })
    })
  },

  /** Wraps a kind 444 welcome rumor in a NIP-59 seal (kind 13) and gift wrap (kind 1059) for `recipient`. */
  wrapWelcome(rumor: unknown, recipient: unknown): Promise<Envelope<string>> {
    return wrapAccountRumor(rumor, recipient, WELCOME_KIND)
  },

  /** Wraps the pinned MDK recovery rumor (kind 1159) in a NIP-59 gift wrap for the recipient. */
  wrapGroupRecovery(rumor: unknown, recipient: unknown): Promise<Envelope<string>> {
    return wrapAccountRumor(rumor, recipient, GROUP_RECOVERY_KIND)
  },

  /** Verifies and decrypts a NIP-59 gift wrap addressed to the unlocked account. */
  unwrapGift(event: unknown): Promise<Envelope<string>> {
    return guarded('invalid-gift', async () => {
      const parsed = parseJson(event)
      if (!isRecord(parsed)) throw new CoreError('bad-input')
      try {
        return await withAccountKey(async (secret) => {
          const unwrapped = await unwrapGiftEvent(secret, parsed)
          return JSON.stringify(unwrapped)
        })
      } catch (error) {
        // The contract gives unwrapGift no crypto-failed: an unusable account record cannot open the gift.
        if (error instanceof CoreError && error.code === 'crypto-failed') throw new CoreError('invalid-gift')
        throw error
      }
    })
  },

  /** Stops the camera. Safe to call when it is not running; no result reaches a callback afterwards. */
  qrStop(): Promise<Envelope<null>> {
    const session = qr
    qr = null
    try {
      session?.stop()
    } catch {
      // The spec gives qrStop no failure code, and the session flags itself stopped before
      // the scanner calls that can throw, so the camera is over either way.
    }
    return Promise.resolve(ok(null))
  },

  /** Encrypts `payload` (base64url UTF-8 <= 32,768 bytes) under the unlocked list key into a backup JSON string. */
  exportBackupFile(payload: unknown, createdAt: unknown): Promise<Envelope<string>> {
    return guarded('crypto-failed', async () => {
      if (typeof createdAt !== 'number' || !Number.isSafeInteger(createdAt) || createdAt < 0) {
        throw new CoreError('bad-input')
      }
      const rawBytes = decodeB64(requireString(payload))
      return await withAccountKey(async (secret) => {
        try {
          return await sealBackupFile(bytesToHex(secret), rawBytes, createdAt)
        } catch (error) {
          rethrowRecordError(error)
        }
      })
    })
  },

  /** Verifies and decrypts a backup JSON string under the unlocked list key, returning base64url 32 KiB bytes. */
  openBackupFile(fileText: unknown): Promise<Envelope<string>> {
    return guarded('corrupt', async () => {
      const text = requireString(fileText)
      return await withAccountKey(async (secret) => {
        try {
          return base64urlnopad.encode(await openSealedBackupFile(bytesToHex(secret), text))
        } catch (error) {
          rethrowRecordError(error)
        }
      })
    })
  },

  /** Verifies and decrypts a backup JSON string under a derived temporary mnemonic identity handle. */
  openBackupFileFor(handle: unknown, fileText: unknown): Promise<Envelope<string>> {
    return guarded('corrupt', async () => {
      const secretHex = identities.get(requireString(handle))
      if (!secretHex) throw new CoreError('bad-input')
      const text = requireString(fileText)
      try {
        return base64urlnopad.encode(await openSealedBackupFile(secretHex, text))
      } catch (error) {
        rethrowRecordError(error)
      }
    })
  },
}

export type CoreApi = typeof api

/** What the bundle entry puts on `globalThis.ilchonCoreReady`. */
export function ready(): Promise<Envelope<CoreApi>> {
  return Promise.resolve(ok(api))
}
