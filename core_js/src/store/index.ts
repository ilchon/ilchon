/**
 * Encrypted storage of one profile.
 * Everything an unlocked profile keeps sits here as ciphertext under one
 * data key (DEK); only the lock opens the DEK.
 *
 *   passkey PRF --HKDF(prfSalt)--+
 *                                +-- KEK --AES-GCM--> wrapped DEK  (inside the lock record)
 *   6-digit PIN --PBKDF2 600k----+
 *   lock record --AES-GCM(device key: non-extractable, in IndexedDB)--> sealed record
 *   DEK --HKDF--> valueKey (AES-GCM), nameKey (AES-GCM), sivKey (HMAC-SHA256)
 *
 * - Only WebCrypto. Every key is non-extractable. AES-GCM nonces are 12 random bytes,
 *   except entry names, whose nonce is HMAC(sivKey, table ‖ 0 ‖ name): the same name
 *   always seals to the same key (lookups need that) and two different names share a
 *   nonce only on a 96-bit HMAC collision.
 * - A value's AAD is its entry key, so a value moved to another entry fails to open.
 * - Requests of one instance reach the backend in call order (one issue chain): a
 *   read sees every write called before it, and a slow write never lands after a
 *   later one.
 * - Never logs. No PIN, PRF output, key, salt, credential id or entry name leaves
 *   this module except inside a sealed record; errors are bare codes.
 */
import { base64urlnopad } from '@scure/base'
import { checkPin, createPasskeyKek, passkeyKek, passkeySupported, PIN_ITERATIONS, pinKek } from '../vault'
import type { DataBatch, LockEntries, MetaKey, SealedBlob, StoreBackend } from './backend'
import { decode, encode } from './codec'
import type { KV, LockChoice, LockMethod, LockStatus, ProfileStorage, Table, Tables } from './types'

export type { LockChoice, LockMethod, LockStatus, ProfileStorage, Table, Tables } from './types'

/** The one entry whose value seal is deterministic, so a batch can compare it without opening it. */
export const WTOKEN_KEY = 'mdk/wtoken'

/** Passkey material a ceremony started in the user's tap already produced. */
export interface PasskeyMaterial {
  kek: CryptoKey
  credId: Uint8Array
  prfSalt: Uint8Array
}

export type MetaPut = { key: MetaKey; value: Uint8Array }

export type RawOp = { op: 'put'; key: string; value: Uint8Array } | { op: 'del'; key: string } | { op: 'delPrefix'; prefix: string }

/** One table of raw bytes. Same seals as a JSON table; no codec. */
export interface RawTable {
  get(key: string): Promise<Uint8Array | null>
  /** Copies the stored ciphertext and sealed entry names, without decrypting. */
  capture(keys: string[]): Promise<Array<[string, Uint8Array]>>
  /** Authenticates and opens the copied entry names and ciphertext under this session. */
  openCopy(entries: Array<[string, Uint8Array]>): Promise<Array<[string, Uint8Array]>>
  /** Restores the exact ciphertext and old format after a failed migration verification. */
  restoreCopy(entries: Array<[string, Uint8Array]>, added: string[], schema: Uint8Array): Promise<void>
  /** Plain names in UTF-16 code unit order. */
  keys(): Promise<string[]>
  /**
   * Seals `ops` (and `expect`, when set), then one backend batch.
   * `expect` is the plaintext bytes of `WTOKEN_KEY`, or null when nothing is compared.
   * `meta` puts go into the lock store's plain entries in the same transaction: all or nothing.
   */
  write(ops: RawOp[], expect: Uint8Array | null, meta?: MetaPut[], createLock?: LockEntries): Promise<void>
}

/**
 * ProfileStorage plus the hooks the facade uses to start a passkey ceremony in the tap
 * and hand that promise to the later vault call. The engine never calls the extra methods.
 */
export interface FacadeStorage extends ProfileStorage {
  /** Closes the open session now: the data key is zeroed and every later call on its tables fails. No-op when none is open. */
  lock(): void
  /** The plain meta entry next to the lock record, readable while locked. */
  readMeta(key: MetaKey): Promise<Uint8Array | undefined>
  /** Puts `value`, or deletes the entry when null. Rejects 'storage-quota' and keeps the old value when there is no room. */
  writeMeta(key: MetaKey, value: Uint8Array | null): Promise<void>
  hasData(): Promise<boolean>
  createRaw(choice: LockChoice, ops: RawOp[], schema: Uint8Array): Promise<Tables>
  beginCreate(): Promise<PasskeyMaterial>
  beginGet(): Promise<CryptoKey>
  armCreate(started: Promise<PasskeyMaterial>): void
  armGet(started: Promise<CryptoKey>): void
}

/** What the sealed lock record holds (JSON inside the device-key seal). */
export interface LockRecord {
  v: 2
  method: 'passkey' | 'pin' | 'none'
  /** passkey: credential id, PRF salt (base64url) */
  credId?: string
  prfSalt?: string
  /** pin: PBKDF2 salt (base64url) and iterations */
  pinSalt?: string
  iter?: number
  /** passkey, pin: iv and AES-GCM ciphertext of the DEK under the KEK (base64url) */
  dekIv?: string
  dek: string
  /** none (development and Node only): `dek` is the raw DEK; marker from src/lib/vault/no-lock.ts */
  marker?: string
  /** PIN attempts that failed since the last success */
  failures: number
  /** unix ms of the last failed attempt; 0 when failures is 0 */
  lastFailAt: number
}

type NoLock = typeof import('../vault/no-lock')

export interface ProfileStorageOptions {
  backend: StoreBackend
  namespace: string
  /** STORE_FORMAT of the engine. A stored format that differs is 'storage-format'. */
  format: number
  /** Development builds and Node only: the module that handles lock method 'none'. */
  noLock?: () => Promise<NoLock>
  now?: () => number
}

const subtle = globalThis.crypto.subtle
const utf8 = (s: string) => new TextEncoder().encode(s)
const b64 = (b: Uint8Array) => base64urlnopad.encode(b)

const RECORD_AAD = utf8('ilchon/lock/v2')
const dekAad = (method: LockMethod) => utf8(`ilchon/dek/v2/${method}`)
const STORE_SALT = utf8('ilchon/store/v2')
const IV_BYTES = 12
const TAG_BYTES = 9
const GCM_TAG_BYTES = 16
const DEK_BYTES = 32
/** Failed PIN attempts that cost no wait. */
const FREE_FAILURES = 4

const fail = (code: string) => new Error(code)
const damaged = () => fail('storage-damaged')

/** Seconds to wait after `f` failed PIN attempts, in ms: 30 s, 1 min, 5 min, 15 min, then 60 min. */
export function waitAfter(f: number): number {
  if (f <= FREE_FAILURES) return 0
  if (f === 5) return 30_000
  if (f === 6) return 60_000
  if (f === 7) return 5 * 60_000
  if (f === 8) return 15 * 60_000
  return 60 * 60_000
}

/**
 * The passkey's name in the OS password manager (synced, shown in plain text): never
 * a key. 'ilchon' for the shipped profile, 'ilchon a' for the development profile ?p=a.
 */
export function passkeyName(namespace: string): string {
  return namespace === 'ilchon:default' ? 'ilchon' : `ilchon ${namespace.slice('ilchon:'.length)}`
}

function b64d(s: unknown): Uint8Array {
  if (typeof s !== 'string') throw damaged()
  try {
    return base64urlnopad.decode(s)
  } catch {
    throw damaged()
  }
}

function concat(a: Uint8Array, b: Uint8Array): Uint8Array {
  const out = new Uint8Array(a.length + b.length)
  out.set(a, 0)
  out.set(b, a.length)
  return out
}

/** Backend failures are 'storage-unavailable' unless they carry one of the codes it may give. */
function backendError(e: unknown): Error {
  const m = e instanceof Error ? e.message : ''
  if (m === 'storage-unavailable' || m === 'storage-damaged' || m === 'reset-failed' || m === 'reloadRequired' || m === 'storage-quota') return e as Error
  const name = typeof e === 'object' && e !== null && 'name' in e ? String((e as { name: unknown }).name) : ''
  if (name === 'QuotaExceededError') return new Error('storage-quota')
  return new Error('storage-unavailable', { cause: e })
}

// ---------------------------------------------------------------- cross-tab lock

const localLocks = new Map<string, Promise<void>>()

/** navigator.locks in the browser; in Node, a promise chain per name in this process. */
function withLock<T>(name: string, fn: () => Promise<T>): Promise<T> {
  const locks = typeof navigator !== 'undefined' ? (navigator as { locks?: LockManager }).locks : undefined
  if (locks && typeof locks.request === 'function') return locks.request(name, fn) as Promise<T>
  const prev = localLocks.get(name) ?? Promise.resolve()
  const run = prev.then(fn)
  localLocks.set(
    name,
    run.then(
      () => {},
      () => {},
    ),
  )
  return run
}

// ---------------------------------------------------------------- the lock record

function isRecord(v: unknown): v is LockRecord {
  if (typeof v !== 'object' || v === null) return false
  const r = v as Record<string, unknown>
  const str = (k: string) => typeof r[k] === 'string'
  if (r.v !== 2 || typeof r.dek !== 'string') return false
  if (!Number.isInteger(r.failures) || (r.failures as number) < 0) return false
  if (typeof r.lastFailAt !== 'number' || !Number.isFinite(r.lastFailAt) || r.lastFailAt < 0) return false
  switch (r.method) {
    case 'passkey':
      return str('credId') && str('prfSalt') && str('dekIv')
    case 'pin':
      return str('pinSalt') && str('dekIv') && Number.isInteger(r.iter) && (r.iter as number) > 0
    case 'none':
      return str('marker')
    default:
      return false
  }
}

async function sealRecord(device: CryptoKey, rec: LockRecord): Promise<SealedBlob> {
  const iv = globalThis.crypto.getRandomValues(new Uint8Array(IV_BYTES))
  const ct = new Uint8Array(await subtle.encrypt({ name: 'AES-GCM', iv, additionalData: RECORD_AAD }, device, utf8(JSON.stringify(rec))))
  return { iv, ct }
}

async function openRecord(device: unknown, blob: unknown): Promise<LockRecord> {
  if (typeof device !== 'object' || device === null) throw damaged()
  const b = blob as Partial<SealedBlob> | null
  if (!b || !(b.iv instanceof Uint8Array) || b.iv.length !== IV_BYTES || !(b.ct instanceof Uint8Array)) throw damaged()
  let plain: Uint8Array
  try {
    plain = new Uint8Array(await subtle.decrypt({ name: 'AES-GCM', iv: b.iv as BufferSource, additionalData: RECORD_AAD }, device as CryptoKey, b.ct as BufferSource))
  } catch {
    throw damaged()
  }
  let rec: unknown
  try {
    rec = JSON.parse(new TextDecoder('utf-8', { fatal: true }).decode(plain))
  } catch {
    throw damaged()
  } finally {
    plain.fill(0)
  }
  if (!isRecord(rec)) throw damaged()
  return rec
}

/** The DEK of a passkey or PIN record. A failed open rejects 'kek-mismatch' (the caller names it). */
async function unwrapDek(kek: CryptoKey, rec: LockRecord): Promise<Uint8Array> {
  const iv = b64d(rec.dekIv)
  const ct = b64d(rec.dek)
  if (iv.length !== IV_BYTES) throw damaged()
  let dek: Uint8Array
  try {
    dek = new Uint8Array(await subtle.decrypt({ name: 'AES-GCM', iv: iv as BufferSource, additionalData: dekAad(rec.method) }, kek, ct as BufferSource))
  } catch {
    throw fail('kek-mismatch')
  }
  if (dek.length !== DEK_BYTES) {
    dek.fill(0)
    throw damaged()
  }
  return dek
}

/** A KEK (or the no-lock module) made from a LockChoice, ready to wrap the DEK. */
type Made = { method: 'passkey'; kek: CryptoKey; credId: Uint8Array; prfSalt: Uint8Array } | { method: 'pin'; kek: CryptoKey; pinSalt: Uint8Array; iter: number } | { method: 'none'; noLock: NoLock }

async function buildRecord(made: Made, dek: Uint8Array): Promise<LockRecord> {
  const base = { v: 2 as const, failures: 0, lastFailAt: 0 }
  if (made.method === 'none') return { ...base, method: 'none', ...made.noLock.sealNone(dek) }
  const iv = globalThis.crypto.getRandomValues(new Uint8Array(IV_BYTES))
  const ct = new Uint8Array(await subtle.encrypt({ name: 'AES-GCM', iv, additionalData: dekAad(made.method) }, made.kek, dek as BufferSource))
  if (made.method === 'passkey') {
    return { ...base, method: 'passkey', credId: b64(made.credId), prfSalt: b64(made.prfSalt), dekIv: b64(iv), dek: b64(ct) }
  }
  return { ...base, method: 'pin', pinSalt: b64(made.pinSalt), iter: made.iter, dekIv: b64(iv), dek: b64(ct) }
}

// ---------------------------------------------------------------- data keys and sealed names

interface DataKeys {
  value: CryptoKey
  /** HMAC key for wtoken value nonces only. Its own HKDF label, like `siv` beside `name`. */
  valueMac: CryptoKey
  name: CryptoKey
  siv: CryptoKey
}

async function dataKeys(dek: Uint8Array): Promise<DataKeys> {
  const base = await subtle.importKey('raw', dek as BufferSource, 'HKDF', false, ['deriveKey', 'deriveBits'])
  const hk = (info: string): HkdfParams => ({ name: 'HKDF', hash: 'SHA-256', salt: STORE_SALT, info: utf8(info) })
  const aes = { name: 'AES-GCM', length: 256 }
  const mac = { name: 'HMAC', hash: 'SHA-256', length: 256 } as const
  const [value, valueMac, name, siv] = await Promise.all([
    subtle.deriveKey(hk('value'), base, aes, false, ['encrypt', 'decrypt']),
    subtle.deriveKey(hk('value-siv'), base, mac, false, ['sign']),
    subtle.deriveKey(hk('name'), base, aes, false, ['encrypt', 'decrypt']),
    subtle.deriveKey(hk('siv'), base, mac, false, ['sign']),
  ])
  return { value, valueMac, name, siv }
}

async function hmac(keys: DataKeys, text: string): Promise<Uint8Array> {
  return new Uint8Array(await subtle.sign('HMAC', keys.siv, utf8(text)))
}

/** 12 base64url characters per table: HMAC(sivKey, "table" ‖ 0 ‖ table)[0..9]. */
async function tableTag(keys: DataKeys, table: string): Promise<string> {
  return b64((await hmac(keys, `table\u0000${table}`)).slice(0, TAG_BYTES))
}

async function sealName(keys: DataKeys, table: string, tag: string, name: string): Promise<string> {
  const iv = (await hmac(keys, `${table}\u0000${name}`)).slice(0, IV_BYTES)
  const ct = new Uint8Array(await subtle.encrypt({ name: 'AES-GCM', iv, additionalData: utf8(table) }, keys.name, utf8(name)))
  return `${tag}.${b64(concat(iv, ct))}`
}

async function openName(keys: DataKeys, table: string, tag: string, key: string): Promise<string> {
  if (!key.startsWith(`${tag}.`)) throw damaged()
  const raw = b64d(key.slice(tag.length + 1))
  if (raw.length < IV_BYTES + GCM_TAG_BYTES) throw damaged()
  try {
    const plain = await subtle.decrypt({ name: 'AES-GCM', iv: raw.subarray(0, IV_BYTES) as BufferSource, additionalData: utf8(table) }, keys.name, raw.subarray(IV_BYTES) as BufferSource)
    return new TextDecoder('utf-8', { fatal: true }).decode(plain)
  } catch {
    throw damaged()
  }
}

/** First 12 bytes of HMAC(value-siv key, entry key ‖ plaintext). Same construction as a name nonce, for one key. */
async function valueNonce(keys: DataKeys, entryKey: string, plain: Uint8Array): Promise<Uint8Array> {
  const head = utf8(entryKey)
  const msg = new Uint8Array(head.length + plain.length)
  msg.set(head, 0)
  msg.set(plain, head.length)
  try {
    const mac = new Uint8Array(await subtle.sign('HMAC', keys.valueMac, msg))
    return mac.slice(0, IV_BYTES)
  } finally {
    msg.fill(0)
  }
}

async function sealValue(keys: DataKeys, entryKey: string, plain: Uint8Array, deterministic = false): Promise<Uint8Array> {
  try {
    const iv = deterministic ? await valueNonce(keys, entryKey, plain) : globalThis.crypto.getRandomValues(new Uint8Array(IV_BYTES))
    const ct = await subtle.encrypt({ name: 'AES-GCM', iv: iv as BufferSource, additionalData: utf8(entryKey) }, keys.value, plain as BufferSource)
    return concat(iv, new Uint8Array(ct))
  } finally {
    plain.fill(0)
  }
}

async function openValue(keys: DataKeys, entryKey: string, sealed: unknown): Promise<unknown> {
  if (!(sealed instanceof Uint8Array) || sealed.length < IV_BYTES + GCM_TAG_BYTES) throw damaged()
  let plain: Uint8Array
  try {
    plain = new Uint8Array(
      await subtle.decrypt({ name: 'AES-GCM', iv: sealed.subarray(0, IV_BYTES) as BufferSource, additionalData: utf8(entryKey) }, keys.value, sealed.subarray(IV_BYTES) as BufferSource),
    )
  } catch {
    throw damaged()
  }
  try {
    return decode(plain)
  } finally {
    plain.fill(0)
  }
}

/** Value bytes as stored, with no codec. A failed authentication is 'storage-damaged'. */
async function openRaw(keys: DataKeys, entryKey: string, sealed: unknown): Promise<Uint8Array> {
  if (!(sealed instanceof Uint8Array) || sealed.length < IV_BYTES + GCM_TAG_BYTES) throw damaged()
  let plain: Uint8Array
  try {
    plain = new Uint8Array(
      await subtle.decrypt({ name: 'AES-GCM', iv: sealed.subarray(0, IV_BYTES) as BufferSource, additionalData: utf8(entryKey) }, keys.value, sealed.subarray(IV_BYTES) as BufferSource),
    )
  } catch {
    throw damaged()
  }
  const copy = plain.slice()
  plain.fill(0)
  return copy
}

const rawTables = new WeakMap<Tables, RawTable>()

/** The raw-byte table of `tables`, if this store made it. */
export function rawOf(tables: Tables): RawTable {
  const raw = rawTables.get(tables)
  if (!raw) throw fail('not-allowed')
  return raw
}

// ---------------------------------------------------------------- the storage

interface TableState {
  tag: Promise<string>
  /** name -> sealed entry key */
  keys: Map<string, Promise<string>>
  /** The table's names, once read; changed when a request is issued. */
  list: Set<string> | null
  loading: Promise<Set<string>> | null
}

interface Open {
  keys: DataKeys
  dek: Uint8Array
  tables: Tables
}

export function createProfileStorage(opts: ProfileStorageOptions): FacadeStorage {
  const { backend, namespace } = opts
  const now = opts.now ?? (() => Date.now())
  const lockName = `ilchon-lock:${namespace}`

  /** Decrypted copy of the lock record: read for method, credId and prfSalt only, never written back. */
  let rec: LockRecord | null = null
  let open: Open | null = null
  /** A passkey ceremony the facade already started. Read synchronously by the next vault call. */
  let presetCreate: Promise<PasskeyMaterial> | null = null
  let presetGet: Promise<CryptoKey> | null = null
  /** The issue chain: each data request creates its backend transaction after the one called before it. */
  let issue: Promise<void> = Promise.resolve()
  /** Requests not yet settled, for create() to wait on what init wrote. */
  const pending = new Set<Promise<unknown>>()

  /**
   * Queues a data request: `prep` (sealing) starts at once; `send` runs in call order
   * and must create its backend transaction synchronously. Resolves with send's result.
   */
  function enqueue<P, T>(prep: Promise<P>, send: (p: P) => Promise<T>): Promise<T> {
    let sent!: Promise<T>
    const step = issue
      .then(() => prep)
      .then((p) => {
        sent = send(p)
      })
    issue = step.then(
      () => {},
      () => {},
    )
    const out = step.then(() => sent)
    pending.add(out)
    const forget = () => void pending.delete(out)
    out.then(forget, forget)
    return out
  }

  function backendCall<T>(p: Promise<T>): Promise<T> {
    return p.catch((e: unknown) => {
      throw backendError(e)
    })
  }

  function makeTables(keys: DataKeys): Tables {
    const states = new Map<string, TableState>()
    const live = () => {
      if (!open || open.keys !== keys) throw fail('not-allowed')
    }

    function state(table: string): TableState {
      if (typeof table !== 'string' || table === '' || table.includes('\u0000')) throw fail('not-allowed')
      let st = states.get(table)
      if (!st) {
        st = { tag: tableTag(keys, table), keys: new Map(), list: null, loading: null }
        states.set(table, st)
      }
      return st
    }

    function entryKey(table: string, st: TableState, name: string): Promise<string> {
      if (typeof name !== 'string') return Promise.reject(fail('not-allowed'))
      let k = st.keys.get(name)
      if (!k) {
        k = st.tag.then((tag) => sealName(keys, table, tag, name))
        st.keys.set(name, k)
        // A failed seal is not kept.
        k.catch(() => st.keys.delete(name))
      }
      return k
    }

    /** Applies a change to the name list now, or once the list being read is there. */
    function onList(st: TableState, fn: (list: Set<string>) => void): void {
      if (st.list) fn(st.list)
      else if (st.loading) st.loading.then(fn, () => {})
    }

    function startLoad(st: TableState, tableName: string, tag: string): void {
      const loading: Promise<Set<string>> = backendCall(backend.keys(`${tag}.`, `${tag}/`))
        .then((ks) => Promise.all(ks.map(async (ek) => [await openName(keys, tableName, tag, ek), ek] as const)))
        .then((pairs) => {
          const list = new Set<string>()
          for (const [n, ek] of pairs) {
            list.add(n)
            if (!st.keys.has(n)) st.keys.set(n, Promise.resolve(ek))
          }
          if (st.loading === loading) {
            st.list = list
            st.loading = null
          }
          return list
        })
      loading.catch(() => {
        if (st.loading === loading) st.loading = null
      })
      st.loading = loading
    }

    /** The name list, loading it if this tab has not read it yet. */
    async function ensureList(st: TableState, tableName: string): Promise<Set<string>> {
      if (st.list) return st.list
      const tag = await st.tag
      if (st.list) return st.list
      if (!st.loading) startLoad(st, tableName, tag)
      const list = await (st.loading as Promise<Set<string>>)
      if (!st.list) st.list = list
      return st.list
    }

    function table<T>(name: string): Table<T> {
      const st = state(name)
      return {
        getItem(key) {
          try {
            live()
          } catch (e) {
            return Promise.reject(e)
          }
          const k = entryKey(name, st, key)
          return enqueue(k, (ek) => backendCall(backend.get(ek)).then((v) => ({ ek, v }))).then(({ ek, v }) => (v === undefined ? null : (openValue(keys, ek, v) as Promise<T>)))
        },
        setItem(key, value) {
          let plain: Uint8Array
          try {
            live()
            // Encoded now: the value as it is at the call is what gets stored.
            plain = encode(value)
          } catch (e) {
            return Promise.reject(e)
          }
          const k = entryKey(name, st, key)
          const sealed = k.then((ek) => sealValue(keys, ek, plain).then((bytes) => ({ ek, bytes })))
          sealed.catch(() => plain.fill(0))
          return enqueue(sealed, ({ ek, bytes }) => {
            const done = backendCall(backend.put(ek, bytes))
            onList(st, (list) => list.add(key))
            return done
          }).then(() => value)
        },
        removeItem(key) {
          try {
            live()
          } catch (e) {
            return Promise.reject(e)
          }
          return enqueue(entryKey(name, st, key), (ek) => {
            const done = backendCall(backend.del(ek))
            onList(st, (list) => list.delete(key))
            return done
          })
        },
        clear() {
          try {
            live()
          } catch (e) {
            return Promise.reject(e)
          }
          return enqueue(st.tag, (tag) => {
            const done = backendCall(backend.delRange(`${tag}.`, `${tag}/`))
            st.list = new Set()
            st.loading = null
            return done
          })
        },
        keys() {
          try {
            live()
          } catch (e) {
            return Promise.reject(e)
          }
          return enqueue(st.tag, (tag) => {
            if (st.list) return Promise.resolve([...st.list].sort())
            // '.' (46) is followed by '/' (47): exactly this table's keys.
            if (!st.loading) startLoad(st, name, tag)
            return (st.loading as Promise<Set<string>>).then((list) => [...list].sort())
          })
        },
      }
    }

    const app = table<unknown>('app')
    const kv: KV = {
      async get<T>(key: string) {
        const v = await app.getItem(key)
        return v === null ? undefined : (v as T)
      },
      async set<T>(key: string, value: T) {
        await app.setItem(key, value)
      },
      del: (key) => app.removeItem(key),
      async keys(prefix = '') {
        return (await app.keys()).filter((k) => k.startsWith(prefix))
      },
    }

    /**
     * The facade's one raw-byte table. Not `app`: that table is the engine's JSON records.
     * Names stay in the same cache as table(), so a batch sees earlier ops of this tab.
     */
    const RAW = 'kv'
    function rawTable(): RawTable {
      const st = state(RAW)
      function applyOps(list: Set<string>, ops: RawOp[]): void {
        for (const op of ops) {
          if (op.op === 'put') list.add(op.key)
          else if (op.op === 'del') list.delete(op.key)
          else {
            for (const name of [...list]) if (op.prefix === '' || name.startsWith(op.prefix)) list.delete(name)
          }
        }
      }
      return {
        get(key) {
          try {
            live()
          } catch (e) {
            return Promise.reject(e)
          }
          if (typeof key !== 'string') return Promise.reject(fail('not-allowed'))
          return enqueue(entryKey(RAW, st, key), (ek) => backendCall(backend.get(ek)).then((v) => ({ ek, v }))).then(({ ek, v }) => (v === undefined ? null : openRaw(keys, ek, v)))
        },
        async capture(names) {
          live()
          return Promise.all(names.map((name) => enqueue(entryKey(RAW, st, name), async (key): Promise<[string, Uint8Array]> => {
            const bytes = await backendCall(backend.get(key))
            if (!(bytes instanceof Uint8Array)) throw damaged()
            return [key, bytes]
          })))
        },
        async openCopy(entries) {
          live()
          const tag = await st.tag
          return Promise.all(entries.map(async ([key, bytes]) => [await openName(keys, RAW, tag, key), await openRaw(keys, key, bytes)]))
        },
        async restoreCopy(entries, added, schema) {
          live()
          const tag = await st.tag
          // Authenticate each entry before allowing a caller to replace encrypted records.
          for (const [key, bytes] of entries) {
            await openName(keys, RAW, tag, key)
            const plain = await openRaw(keys, key, bytes)
            plain.fill(0)
          }
          const deleted = await Promise.all(added.map((name) => entryKey(RAW, st, name)))
          await enqueue(Promise.resolve(), () => {
            live()
            st.list = null
            st.loading = null
            return backendCall(backend.writeBatch({
              ops: [
                ...entries.map(([key, value]) => ({ op: 'put' as const, key, value })),
                ...deleted.map((key) => ({ op: 'del' as const, key })),
              ],
              expect: null,
              names: null,
              meta: [{ key: 'meta:schema', value: schema }],
            }))
          })
        },
        keys() {
          try {
            live()
          } catch (e) {
            return Promise.reject(e)
          }
          return enqueue(st.tag, (tag) => {
            if (st.list) return Promise.resolve([...st.list].sort())
            if (!st.loading) startLoad(st, RAW, tag)
            return (st.loading as Promise<Set<string>>).then((list) => [...list].sort())
          })
        },
        write(ops, expectPlain, metaPuts, createLock) {
          try {
            live()
          } catch (e) {
            return Promise.reject(e)
          }
          // Requests called before this one. A prefix delete reads the name list only after they are issued.
          const earlier = issue
          const prepared = (async (): Promise<{ batch: DataBatch }> => {
            const tag = await st.tag
            const hasPrefix = ops.some((op) => op.op === 'delPrefix')
            if (hasPrefix) await earlier
            // delPrefix has to name real keys before the transaction, from this tab's list.
            const working = hasPrefix ? new Set(await ensureList(st, RAW)) : null
            const before = working ? [...working] : []
            const sealed: DataBatch['ops'] = []
            for (const op of ops) {
              if (op.op === 'put') {
                const ek = await entryKey(RAW, st, op.key)
                // A copy: sealValue zeroes its buffer, and only this key's nonce is a function of the bytes.
                sealed.push({ op: 'put', key: ek, value: await sealValue(keys, ek, op.value.slice(), op.key === WTOKEN_KEY) })
                working?.add(op.key)
              } else if (op.op === 'del') {
                sealed.push({ op: 'del', key: await entryKey(RAW, st, op.key) })
                working?.delete(op.key)
              } else if (working) {
                for (const name of [...working]) {
                  if (op.prefix !== '' && !name.startsWith(op.prefix)) continue
                  sealed.push({ op: 'del', key: await entryKey(RAW, st, name) })
                  working.delete(name)
                }
              }
            }
            let expect: DataBatch['expect'] = null
            if (expectPlain) {
              const ek = await entryKey(RAW, st, WTOKEN_KEY)
              expect = { key: ek, bytes: await sealValue(keys, ek, expectPlain.slice(), true) }
            }
            const nameKeys = hasPrefix ? await Promise.all(before.map((name) => entryKey(RAW, st, name))) : null
            return {
              batch: {
                ops: sealed,
                expect,
                names: nameKeys ? { lo: `${tag}.`, hi: `${tag}/`, keys: nameKeys } : null,
                ...(metaPuts && metaPuts.length > 0 ? { meta: metaPuts } : {}),
                ...(createLock ? { createLock } : {}),
              },
            }
          })()
          return enqueue(prepared, (ready) => {
            // The name list changes when the batch is issued, so a later keys() sees this batch.
            // A failed batch drops the list: the next read loads it from storage, where nothing of it landed.
            let failed = false
            const install = (list: Set<string>) => {
              if (!failed) applyOps(list, ops)
            }
            if (st.list) install(st.list)
            else if (st.loading) st.loading.then(install, () => {})
            const done = backendCall(backend.writeBatch(ready.batch))
            return done.then(
              () => undefined,
              (e: unknown) => {
                failed = true
                st.list = null
                st.loading = null
                throw e
              },
            )
          })
        },
      }
    }

    const tables: Tables = { kv, table }
    rawTables.set(tables, rawTable())
    return tables
  }

  async function openWith(dek: Uint8Array): Promise<Tables> {
    const keys = await dataKeys(dek)
    close()
    const tables = makeTables(keys)
    open = { keys, dek, tables }
    return tables
  }

  function close(): void {
    if (open) open.dek.fill(0)
    open = null
  }

  /** Waits until every request issued so far has settled; rejects with the first failure. */
  async function drain(): Promise<void> {
    await issue
    await Promise.all([...pending])
  }

  /** The lock record on disk, opened. Read failures are storage-unavailable, everything else storage-damaged. */
  async function readDisk(): Promise<{ device: CryptoKey; record: LockRecord }> {
    const e: LockEntries = await backendCall(backend.readLock())
    if (!e.record) throw fail('not-allowed')
    const record = await openRecord(e.device, e.record)
    return { device: e.device as CryptoKey, record }
  }

  async function writeRecord(device: CryptoKey, record: LockRecord): Promise<void> {
    const sealed = await sealRecord(device, record)
    await backendCall(backend.writeLock({ record: sealed }))
  }

  /**
   * Starts making a KEK for `choice`. Called before any await of create and relock,
   * so a passkey ceremony starts inside the user's tap. Throws 'weak-pin' and
   * 'not-allowed' at once.
   */
  function startKek(choice: LockChoice): Promise<Made> {
    switch (choice?.method) {
      case 'passkey':
        return createPasskeyKek(passkeyName(namespace)).then((r) => ({ method: 'passkey' as const, ...r }))
      case 'pin': {
        checkPin(choice.pin)
        const pinSalt = globalThis.crypto.getRandomValues(new Uint8Array(16))
        return pinKek(choice.pin, pinSalt, PIN_ITERATIONS).then((kek) => ({ method: 'pin' as const, kek, pinSalt, iter: PIN_ITERATIONS }))
      }
      case 'none':
        if (!opts.noLock) throw fail('not-allowed')
        return opts.noLock().then((noLock) => ({ method: 'none' as const, noLock }))
      default:
        throw fail('not-allowed')
    }
  }

  /** 7: count first, then try. The attempt counts even when the page dies during the KDF. */
  async function pinAttempt(pin: string): Promise<Uint8Array> {
    const counted = await withLock(lockName, async () => {
      const { device, record } = await readDisk()
      if (record.method !== 'pin') throw fail('not-allowed')
      // A clock before 1970 would make a record that no longer reads as one.
      const t = Math.max(0, now())
      // The clock went back: the wait starts again from now.
      if (record.lastFailAt > t) {
        record.lastFailAt = t
        await writeRecord(device, record)
      }
      rec = record
      if (record.failures >= FREE_FAILURES + 1 && t < record.lastFailAt + waitAfter(record.failures)) throw fail('pin-wait')
      record.failures += 1
      record.lastFailAt = t
      // A try that cannot be counted is not made.
      await writeRecord(device, record)
      rec = record
      return record
    })
    const kek = await pinKek(typeof pin === 'string' ? pin : '', b64d(counted.pinSalt), counted.iter ?? PIN_ITERATIONS)
    let dek: Uint8Array
    try {
      dek = await unwrapDek(kek, counted)
    } catch (e) {
      throw (e as Error).message === 'kek-mismatch' ? fail('wrong-pin') : e
    }
    try {
      await withLock(lockName, async () => {
        const { device, record } = await readDisk()
        record.failures = 0
        record.lastFailAt = 0
        await writeRecord(device, record)
        rec = record
      })
    } catch {
      // Unlocked anyway; the count stays until the next success.
    }
    return dek
  }

  /** passkey: the KEK comes first (the ceremony), then the record on disk opens the DEK. */
  async function passkeyDek(kekPromise: Promise<CryptoKey>): Promise<Uint8Array> {
    const kek = await kekPromise
    return withLock(lockName, async () => {
      const { record } = await readDisk()
      if (record.method !== 'passkey') throw fail('not-allowed')
      try {
        return await unwrapDek(kek, record)
      } catch (e) {
        throw (e as Error).message === 'kek-mismatch' ? fail('corrupt') : e
      }
    })
  }

  async function noneDek(): Promise<Uint8Array> {
    if (!opts.noLock) throw damaged()
    const m = await opts.noLock()
    return withLock(lockName, async () => {
      const { record } = await readDisk()
      return m.openNone(record)
    })
  }

  /** Before the first await: the passkey get() for this record. */
  function startPasskeyGet(r: LockRecord): Promise<CryptoKey> {
    let credId: Uint8Array
    let prfSalt: Uint8Array
    try {
      credId = b64d(r.credId)
      prfSalt = b64d(r.prfSalt)
    } catch (e) {
      return Promise.reject(e)
    }
    return passkeyKek(credId, prfSalt)
  }

  async function create(choice: LockChoice, init: (tables: Tables, lock: LockEntries) => Promise<void>): Promise<Tables> {
    const preset = presetCreate
    presetCreate = null
    // No preset: startKek runs now, before the first await, so a passkey ceremony stays in the tap.
    const making = preset && choice?.method === 'passkey' ? preset.then((m) => ({ method: 'passkey' as const, kek: m.kek, credId: m.credId, prfSalt: m.prfSalt })) : startKek(choice)
    const made = await making
    return withLock(lockName, async () => {
      const existing = await backendCall(backend.readLock())
      if (existing.record) throw fail('identity-exists')
      const dek = globalThis.crypto.getRandomValues(new Uint8Array(DEK_BYTES))
      try {
        const tables = await openWith(dek)
        const record = await buildRecord(made, dek)
        const device = await subtle.generateKey({ name: 'AES-GCM', length: 256 }, false, ['encrypt', 'decrypt'])
        const sealed = await sealRecord(device, record)
        await init(tables, { device, record: sealed, format: opts.format })
        rec = record
        return tables
      } catch (err) {
        close()
        dek.fill(0)
        throw err
      }
    })
  }

  const storage: FacadeStorage = {
    async status() {
      const e: LockEntries = await backendCall(backend.readLock())
      if (!e.record) {
        rec = null
        return null
      }
      // Before opening the record: another format may mean another record shape.
      if (e.format === undefined || e.format !== opts.format) throw fail('storage-format')
      if (!e.device) throw damaged()
      const record = await openRecord(e.device, e.record)
      if (record.method === 'none' && !opts.noLock) throw damaged()
      rec = record
      return { method: record.method, waitUntil: record.failures > FREE_FAILURES ? record.lastFailAt + waitAfter(record.failures) : 0 }
    },

    create(choice, init) {
      return create(choice, async (tables, lock) => {
        // What an earlier create left before it could write its lock record.
        await backendCall(backend.clearData())
        await init(tables)
        await drain()
        await backendCall(backend.writeLock(lock))
      })
    },

    createRaw(choice, ops, schema) {
      return create(choice, async (tables, lock) => {
        if (await storage.hasData()) throw damaged()
        await rawOf(tables).write(ops, null, [{ key: 'meta:schema', value: schema }], lock)
      })
    },

    async unlock(proof) {
      const getting = presetGet
      presetGet = null
      const r = rec
      if (!r || !proof || proof.method !== r.method) throw fail('not-allowed')
      let dek: Uint8Array
      if (proof.method === 'passkey') dek = await passkeyDek(getting ?? startPasskeyGet(r))
      else if (proof.method === 'pin') dek = await pinAttempt(proof.pin)
      else dek = await noneDek()
      try {
        return await openWith(dek)
      } catch (e) {
        dek.fill(0)
        throw e
      }
    },

    async verify(proof) {
      const getting = presetGet
      presetGet = null
      const r = rec
      if (!open || !r || !proof || proof.method !== r.method) throw fail('not-allowed')
      let dek: Uint8Array
      if (proof.method === 'passkey') dek = await passkeyDek(getting ?? startPasskeyGet(r))
      else if (proof.method === 'pin') dek = await pinAttempt(proof.pin)
      else dek = await noneDek()
      // Opening the inner wrap is the proof; the DEK is not compared.
      dek.fill(0)
    },

    async relock(choice) {
      const preset = presetCreate
      presetCreate = null
      if (!open) throw fail('not-allowed')
      const making = preset && choice?.method === 'passkey' ? preset.then((m) => ({ method: 'passkey' as const, kek: m.kek, credId: m.credId, prfSalt: m.prfSalt })) : startKek(choice)
      const made = await making
      await withLock(lockName, async () => {
        if (!open) throw fail('not-allowed')
        const { device } = await readDisk()
        const record = await buildRecord(made, open.dek)
        // Same device key, same data, same format: only the record changes.
        await writeRecord(device, record)
        rec = record
      })
    },

    passkeySupported() {
      return passkeySupported()
    },

    beginCreate() {
      return createPasskeyKek(passkeyName(namespace))
    },

    beginGet() {
      const r = rec
      if (!r || r.method !== 'passkey') return Promise.reject(fail('not-allowed'))
      return startPasskeyGet(r)
    },

    armCreate(started) {
      presetCreate = started
    },

    armGet(started) {
      presetGet = started
    },

    lock() {
      close()
    },

    readMeta: (key) => backendCall(backend.readMeta(key)),

    writeMeta: (key, value) => backendCall(backend.writeMeta(key, value)),

    hasData: async () => (await backendCall(backend.keys('', '\uffff'))).length > 0,

    async wipe() {
      close()
      rec = null
      try {
        await backend.destroy()
      } catch (e) {
        throw e instanceof Error && e.message === 'reset-failed' ? e : fail('reset-failed')
      }
    },
  }
  return storage
}
