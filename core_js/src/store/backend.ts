/**
 * Raw bytes under the encryption layer of src/lib/store.
 * Two object stores in one database per profile:
 *   lock  'device' (non-extractable CryptoKey), 'record' (sealed lock record), 'format'
 *   data  sealed entry name -> iv ‖ AES-GCM ciphertext
 * Nothing here sees a key, a name or a value in plain text.
 */

export interface SealedBlob {
  iv: Uint8Array
  ct: Uint8Array
}
export interface LockEntries {
  device?: CryptoKey
  record?: SealedBlob
  format?: number
}

/**
 * Raw bytes under the encryption layer. One per profile. Every method creates its
 * IndexedDB transaction synchronously during the call, so transactions follow call
 * order. Failures reject Error('storage-unavailable'), except writeBatch, which may also
 * reject Error('reloadRequired') or Error('storage-quota').
 */
/** Plain-text entries next to the lock record, readable before unlock. Stored in the `lock` object store under these names. */
export type MetaKey = 'meta:schema' | 'meta:snapshot' | 'meta:replaced'
export const META_KEYS: readonly MetaKey[] = ['meta:schema', 'meta:snapshot', 'meta:replaced']

export interface DataBatch {
  /** Applied in order. Nothing is stored unless every check and every op succeeds. */
  ops: Array<{ op: 'put'; key: string; value: Uint8Array } | { op: 'del'; key: string }>
  /** Stored bytes at `key` must equal `bytes` (no decrypt). Missing or different rejects 'reloadRequired'. */
  expect: { key: string; bytes: Uint8Array } | null
  /** Keys k with lo <= k < hi must be exactly `keys`. A difference rejects 'reloadRequired'. */
  names: { lo: string; hi: string; keys: string[] } | null
  /** Puts into the lock store's plain meta entries, in the same transaction as `ops`. A failure stores neither. */
  meta?: Array<{ key: MetaKey; value: Uint8Array }>
  /** The new lock record. Present only when installing an empty profile. */
  createLock?: LockEntries
}

export interface StoreBackend {
  readLock(): Promise<LockEntries>
  /** One transaction, durability 'strict'. Fields left out keep their stored value. */
  writeLock(entries: LockEntries): Promise<void>
  /** The plain meta entry, or undefined. */
  readMeta(key: MetaKey): Promise<Uint8Array | undefined>
  /** Puts `value`, or deletes the entry when null, in one transaction. Rejects 'storage-quota' when there is no room; the old value stays. */
  writeMeta(key: MetaKey, value: Uint8Array | null): Promise<void>
  get(key: string): Promise<Uint8Array | undefined>
  put(key: string, value: Uint8Array): Promise<void>
  del(key: string): Promise<void>
  /** Keys k with lo <= k < hi, sorted, without values. */
  keys(lo: string, hi: string): Promise<string[]>
  delRange(lo: string, hi: string): Promise<void>
  clearData(): Promise<void>
  /**
   * One data transaction, durability 'strict': checks, then every op, or nothing.
   * The caller has already sealed; this method does no crypto (an IndexedDB transaction
   * commits itself if the callback waits on anything other than its own requests).
   */
  writeBatch(batch: DataBatch): Promise<void>
  /** Closes and deletes everything. Rejects 'reset-failed' when blocked for 5 s. */
  destroy(): Promise<void>
}

export interface MemoryBackend extends StoreBackend {
  /** Test view of everything stored. */
  raw(): { lock: LockEntries; data: Map<string, Uint8Array>; meta: Map<MetaKey, Uint8Array> }
  /** Called before each lock or data write; a returned promise holds the write until it settles. */
  onWrite?: (kind: 'lock' | 'data') => void | Promise<void>
  /** The next call of `op` rejects Error('storage-unavailable'). */
  failNext(op: 'readLock' | 'writeLock' | 'get' | 'put' | 'readMeta' | 'writeMeta'): void
  /**
   * The next writeBatch applies `afterOps` ops to a scratch map, then rejects
   * Error('storage-unavailable') and keeps the stored map. `afterOps` equal to the
   * batch length fails after the last scratch op, still with nothing stored. Meta puts of the batch
   * are part of the scratch state: they are stored only when the batch is.
   */
  failNextBatch(afterOps: number): void
}

const unavailable = (cause?: unknown) => new Error('storage-unavailable', cause === undefined ? undefined : { cause })

function sameBytes(a: Uint8Array | undefined, b: Uint8Array): boolean {
  if (a === undefined || a.length !== b.length) return false
  for (let i = 0; i < a.length; i++) if (a[i] !== b[i]) return false
  return true
}

function sameKeySet(have: string[], want: string[]): boolean {
  if (have.length !== want.length) return false
  const left = [...have].sort()
  const right = [...want].sort()
  for (let i = 0; i < left.length; i++) if (left[i] !== right[i]) return false
  return true
}

/** QuotaExceededError stays visible; everything else is storage-unavailable. reloadRequired passes through. */
function batchError(e: unknown): Error {
  if (e instanceof Error && (e.message === 'reloadRequired' || e.message === 'storage-quota' || e.message === 'storage-unavailable')) return e
  const name = typeof e === 'object' && e !== null && 'name' in e ? String((e as { name: unknown }).name) : ''
  if (name === 'QuotaExceededError') return new Error('storage-quota')
  return unavailable(e)
}

// ---------------------------------------------------------------- IndexedDB

/** How long a deletion blocked by another open connection may take before it fails. */
const DELETE_BLOCKED_MS = 5_000
const LOCK = 'lock'
const DATA = 'data'

function request<T>(req: IDBRequest<T>): Promise<T> {
  return new Promise((resolve, reject) => {
    req.onsuccess = () => resolve(req.result)
    req.onerror = () => reject(unavailable(req.error))
  })
}

function finished(tx: IDBTransaction): Promise<void> {
  return new Promise((resolve, reject) => {
    tx.oncomplete = () => resolve()
    tx.onerror = () => reject(unavailable(tx.error))
    tx.onabort = () => reject(unavailable(tx.error))
  })
}

/**
 * The browser backend. The database opens on first use. While it is opening, calls
 * wait on the same promise and create their transactions in call order once it is
 * open. Another tab deleting or upgrading it closes this connection and calls
 * `onClosedByOther` (the app reloads).
 */
export function indexedDbBackend(dbName: string, onClosedByOther: () => void): StoreBackend {
  let opening: Promise<IDBDatabase> | null = null
  let closed = false

  function open(): Promise<IDBDatabase> {
    if (closed) return Promise.reject(unavailable())
    opening ??= new Promise<IDBDatabase>((resolve, reject) => {
      let req: IDBOpenDBRequest
      try {
        req = indexedDB.open(dbName, 1)
      } catch (e) {
        reject(unavailable(e))
        return
      }
      req.onupgradeneeded = () => {
        const db = req.result
        if (!db.objectStoreNames.contains(LOCK)) db.createObjectStore(LOCK)
        if (!db.objectStoreNames.contains(DATA)) db.createObjectStore(DATA)
      }
      req.onsuccess = () => {
        const db = req.result
        db.onversionchange = () => {
          db.close()
          closed = true
          onClosedByOther()
        }
        // The browser closed it (storage cleared, connection lost): open again next time.
        db.onclose = () => {
          opening = null
        }
        resolve(db)
      }
      req.onerror = () => reject(unavailable(req.error))
      req.onblocked = () => reject(unavailable())
    })
    // A failed open is not kept: the next call tries again.
    opening.catch(() => {
      opening = null
    })
    return opening
  }

  /** Runs `fn` with a fresh transaction, created in call order; any throw is storage-unavailable. */
  function withTx<T>(store: string, mode: IDBTransactionMode, fn: (s: IDBObjectStore, tx: IDBTransaction) => Promise<T>, strict = false): Promise<T> {
    return open().then((db) => {
      let tx: IDBTransaction
      try {
        tx = strict ? db.transaction(store, mode, { durability: 'strict' }) : db.transaction(store, mode)
        return fn(tx.objectStore(store), tx).catch((e: unknown) => {
          throw e instanceof Error && (e.message === 'storage-unavailable' || e.message === 'storage-damaged') ? e : unavailable(e)
        })
      } catch (e) {
        return Promise.reject(unavailable(e))
      }
    })
  }

  return {
    readLock() {
      return withTx(LOCK, 'readonly', async (s) => {
        const [device, record, format] = await Promise.all([request(s.get('device')), request(s.get('record')), request(s.get('format'))])
        return { device, record, format } as LockEntries
      })
    },
    writeLock(entries) {
      return withTx(
        LOCK,
        'readwrite',
        (s, tx) => {
          const done = finished(tx)
          if (entries.device !== undefined) s.put(entries.device, 'device')
          if (entries.record !== undefined) s.put(entries.record, 'record')
          if (entries.format !== undefined) s.put(entries.format, 'format')
          return done
        },
        true,
      )
    },
    readMeta(key) {
      return withTx(LOCK, 'readonly', async (s) => {
        const value = await request(s.get(key))
        if (value !== undefined && !(value instanceof Uint8Array)) throw new Error('storage-damaged')
        return value
      })
    },
    writeMeta(key, value) {
      const copy = value === null ? null : value.slice()
      return open().then((db) => {
        let tx: IDBTransaction
        try {
          tx = db.transaction(LOCK, 'readwrite', { durability: 'strict' })
        } catch (e) {
          return Promise.reject(batchError(e))
        }
        let quota = false
        const done = new Promise<void>((resolve, reject) => {
          tx.oncomplete = () => resolve()
          tx.onabort = () => reject(quota ? new Error('storage-quota') : batchError(tx.error))
          tx.onerror = () => {
            if (tx.error?.name === 'QuotaExceededError') quota = true
          }
        })
        try {
          const req = copy === null ? tx.objectStore(LOCK).delete(key) : tx.objectStore(LOCK).put(copy, key)
          req.onerror = () => {
            if (req.error?.name === 'QuotaExceededError') quota = true
          }
        } catch (e) {
          try {
            tx.abort()
          } catch {
            // Already finishing: onabort rejects `done`.
          }
          return Promise.reject(batchError(e))
        }
        return done
      })
    },
    get(key) {
      return withTx(DATA, 'readonly', (s) => request(s.get(key)) as Promise<Uint8Array | undefined>)
    },
    put(key, value) {
      return withTx(DATA, 'readwrite', (s, tx) => {
        const done = finished(tx)
        s.put(value, key)
        return done
      })
    },
    del(key) {
      return withTx(DATA, 'readwrite', (s, tx) => {
        const done = finished(tx)
        s.delete(key)
        return done
      })
    },
    keys(lo, hi) {
      return withTx(DATA, 'readonly', (s) => request(s.getAllKeys(IDBKeyRange.bound(lo, hi, false, true))).then((ks) => ks.map(String)))
    },
    delRange(lo, hi) {
      return withTx(DATA, 'readwrite', (s, tx) => {
        const done = finished(tx)
        s.delete(IDBKeyRange.bound(lo, hi, false, true))
        return done
      })
    },
    clearData() {
      return withTx(DATA, 'readwrite', (s, tx) => {
        const done = finished(tx)
        s.clear()
        return done
      })
    },
    writeBatch(batch) {
      // Copies now: the caller may reuse its buffers after this returns.
      const ops = batch.ops.map((op) => (op.op === 'put' ? { op: 'put' as const, key: op.key, value: op.value.slice() } : { op: 'del' as const, key: op.key }))
      const expect = batch.expect ? { key: batch.expect.key, bytes: batch.expect.bytes.slice() } : null
      const names = batch.names ? { lo: batch.names.lo, hi: batch.names.hi, keys: batch.names.keys.slice() } : null
      const meta = (batch.meta ?? []).map((m) => ({ key: m.key, value: m.value.slice() }))
      const createLock = batch.createLock
      return open().then((db) => {
        let tx: IDBTransaction
        try {
          tx = db.transaction(meta.length > 0 || createLock ? [DATA, LOCK] : DATA, 'readwrite', { durability: 'strict' })
        } catch (e) {
          return Promise.reject(batchError(e))
        }
        const store = tx.objectStore(DATA)
        let quota = false
        let reason: Error | null = null
        const done = new Promise<void>((resolve, reject) => {
          tx.oncomplete = () => resolve()
          tx.onabort = () => reject(reason ?? (quota ? new Error('storage-quota') : batchError(tx.error)))
          tx.onerror = () => {
            if (tx.error?.name === 'QuotaExceededError') quota = true
          }
        })
        const fail = (error: Error) => {
          reason = error
          try {
            tx.abort()
          } catch {
            // Already finishing: onabort rejects `done` when the abort lands.
          }
        }
        const apply = () => {
          const flagQuota = (req: IDBRequest) => {
            req.onerror = () => {
              if (req.error?.name === 'QuotaExceededError') quota = true
            }
          }
          for (const op of ops) {
            flagQuota(op.op === 'put' ? store.put(op.value, op.key) : store.delete(op.key))
          }
          if (createLock) {
            const lock = tx.objectStore(LOCK)
            flagQuota(lock.put(createLock.device, 'device'))
            flagQuota(lock.put(createLock.record, 'record'))
            flagQuota(lock.put(createLock.format, 'format'))
          }
          for (const m of meta) {
            flagQuota(tx.objectStore(LOCK).put(m.value, m.key))
          }
        }
        // Reads are IDB requests only. Their success handlers apply the ops before returning,
        // so the transaction stays open. No crypto, no other await.
        if (!names && !expect) {
          try {
            apply()
          } catch (e) {
            fail(batchError(e))
          }
          return done
        }
        let pending = (names ? 1 : 0) + (expect ? 1 : 0)
        let keyResult: string[] | null = null
        let expectResult: Uint8Array | undefined
        let sawExpect = false
        const finishReads = () => {
          pending -= 1
          if (pending !== 0 || reason) return
          try {
            if (names && (keyResult === null || !sameKeySet(keyResult, names.keys))) {
              fail(new Error('reloadRequired'))
              return
            }
            if (expect && (!sawExpect || !sameBytes(expectResult, expect.bytes))) {
              fail(new Error('reloadRequired'))
              return
            }
            apply()
          } catch (e) {
            fail(batchError(e))
          }
        }
        if (names) {
          const req = store.getAllKeys(IDBKeyRange.bound(names.lo, names.hi, false, true))
          req.onsuccess = () => {
            keyResult = req.result.map(String)
            finishReads()
          }
          req.onerror = () => {
            if (req.error?.name === 'QuotaExceededError') quota = true
          }
        }
        if (expect) {
          const req = store.get(expect.key)
          req.onsuccess = () => {
            const value = req.result
            expectResult = value instanceof Uint8Array ? value : undefined
            sawExpect = true
            finishReads()
          }
          req.onerror = () => {
            if (req.error?.name === 'QuotaExceededError') quota = true
          }
        }
        return done
      })
    },
    async destroy() {
      const was = opening
      opening = null
      if (was) {
        try {
          ;(await was).close()
        } catch {
          // It never opened: nothing to close.
        }
      }
      await new Promise<void>((resolve, reject) => {
        let timer: ReturnType<typeof setTimeout> | undefined
        let req: IDBOpenDBRequest
        try {
          req = indexedDB.deleteDatabase(dbName)
        } catch {
          reject(new Error('reset-failed'))
          return
        }
        req.onsuccess = () => {
          if (timer !== undefined) clearTimeout(timer)
          resolve()
        }
        req.onerror = () => {
          if (timer !== undefined) clearTimeout(timer)
          reject(new Error('reset-failed'))
        }
        // Blocked may still turn into success when the other connection closes.
        req.onblocked = () => {
          timer ??= setTimeout(() => reject(new Error('reset-failed')), DELETE_BLOCKED_MS)
        }
      })
    },
  }
}

// ---------------------------------------------------------------- memory

/**
 * Node and tests. Requests run one after another in call order, like IndexedDB
 * transactions on one store; `onWrite` can hold a write (and everything after it).
 * Values are copied in and out.
 */
export function memoryBackend(): MemoryBackend {
  let lock: LockEntries = {}
  const data = new Map<string, Uint8Array>()
  const meta = new Map<MetaKey, Uint8Array>()
  const fail = new Set<string>()
  let batchFail: number | null = null
  let tail: Promise<unknown> = Promise.resolve()

  const sorted = (lo: string, hi: string) => [...data.keys()].filter((k) => k >= lo && k < hi).sort()

  function run<T>(op: string, write: 'lock' | 'data' | null, fn: () => T): Promise<T> {
    const result = tail.then(async () => {
      if (fail.delete(op)) throw unavailable()
      if (write && backend.onWrite) await backend.onWrite(write)
      return fn()
    })
    tail = result.catch(() => {})
    return result
  }

  const copyLock = (e: LockEntries): LockEntries => ({
    ...(e.device !== undefined ? { device: e.device } : {}),
    ...(e.record !== undefined ? { record: { iv: e.record.iv.slice(), ct: e.record.ct.slice() } } : {}),
    ...(e.format !== undefined ? { format: e.format } : {}),
  })

  const backend: MemoryBackend = {
    readLock: () => run('readLock', null, () => copyLock(lock)),
    writeLock: (entries) => {
      const copy = copyLock(entries)
      return run('writeLock', 'lock', () => {
        lock = { ...lock, ...copy }
      })
    },
    readMeta: (key) =>
      run('readMeta', null, () => {
        const v = meta.get(key)
        return v === undefined ? undefined : v.slice()
      }),
    writeMeta: (key, value) => {
      const copy = value === null ? null : value.slice()
      return run('writeMeta', 'lock', () => {
        if (copy === null) meta.delete(key)
        else meta.set(key, copy)
      })
    },
    get: (key) =>
      run('get', null, () => {
        const v = data.get(key)
        return v === undefined ? undefined : v.slice()
      }),
    put: (key, value) => {
      const copy = value.slice()
      return run('put', 'data', () => {
        data.set(key, copy)
      })
    },
    del: (key) =>
      run('del', 'data', () => {
        data.delete(key)
      }),
    keys: (lo, hi) => run('keys', null, () => sorted(lo, hi)),
    delRange: (lo, hi) =>
      run('delRange', 'data', () => {
        for (const k of sorted(lo, hi)) data.delete(k)
      }),
    clearData: () =>
      run('clearData', 'data', () => {
        data.clear()
      }),
    writeBatch(batch) {
      const ops = batch.ops.map((op) => (op.op === 'put' ? { op: 'put' as const, key: op.key, value: op.value.slice() } : { op: 'del' as const, key: op.key }))
      const expect = batch.expect ? { key: batch.expect.key, bytes: batch.expect.bytes.slice() } : null
      const names = batch.names ? { lo: batch.names.lo, hi: batch.names.hi, keys: batch.names.keys.slice() } : null
      const metaPuts = (batch.meta ?? []).map((m) => ({ key: m.key, value: m.value.slice() }))
      const createLock = batch.createLock && copyLock(batch.createLock)
      return run('writeBatch', 'data', () => {
        // Consumed even when a check fails, so a missed injection cannot land on a later batch.
        const stop = batchFail
        batchFail = null
        if (names) {
          const have = [...data.keys()].filter((k) => k >= names.lo && k < names.hi)
          if (!sameKeySet(have, names.keys)) throw new Error('reloadRequired')
        }
        if (expect && !sameBytes(data.get(expect.key), expect.bytes)) throw new Error('reloadRequired')
        const next = new Map(data)
        for (let i = 0; i < ops.length; i++) {
          if (stop !== null && i === stop) throw unavailable()
          const op = ops[i]!
          if (op.op === 'put') next.set(op.key, op.value)
          else next.delete(op.key)
        }
        if (stop !== null && stop >= ops.length) throw unavailable()
        if (createLock) lock = { ...lock, ...createLock }
        data.clear()
        for (const [k, v] of next) data.set(k, v)
        for (const m of metaPuts) meta.set(m.key, m.value)
      })
    },
    destroy: () =>
      run('destroy', null, () => {
        lock = {}
        data.clear()
        meta.clear()
      }),
    raw: () => ({ lock: copyLock(lock), data: new Map([...data].map(([k, v]) => [k, v.slice()])), meta: new Map([...meta].map(([k, v]) => [k, v.slice()])) }),
    failNext(op) {
      fail.add(op)
    },
    failNextBatch(afterOps) {
      batchFail = afterOps
    },
  }
  return backend
}
