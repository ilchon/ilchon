import assert from 'node:assert/strict'
import { describe, test } from 'node:test'
import { base64urlnopad } from '@scure/base'
import { api, useTestBackend, type Envelope } from './facade'
import { memoryBackend, type MemoryBackend } from './store/backend'

const noLock = () => import('./vault/no-lock')
const none = JSON.stringify({ kind: 'none' })
const wtoken = 'mdk/wtoken'

function fresh(): MemoryBackend {
  const backend = memoryBackend()
  useTestBackend(backend, noLock)
  return backend
}

const raw = (a: number, b = 0) => Uint8Array.from([a, b])
const b64 = (a: number, b = 0) => base64urlnopad.encode(raw(a, b))
const put = (key: string, a: number, b = 0) => ({ op: 'put', key, value: b64(a, b) })
const batch = (ops: unknown[], expect: string | null = null) => JSON.stringify({ ops, expect })

function assertFail(env: Envelope<unknown>, code: string): void {
  assert.deepEqual(env, { ok: false, code })
}

async function createNone(initial: unknown[] = []): Promise<string> {
  const created = await api.vaultCreate(none, JSON.stringify(initial))
  assert.equal(created.ok, true)
  if (!created.ok) throw new Error('create')
  return created.value
}

async function keysOf(table: string, prefix = ''): Promise<string[]> {
  const env = await api.kvKeys(table, prefix)
  assert.equal(env.ok, true)
  if (!env.ok) throw new Error('keys')
  return JSON.parse(env.value) as string[]
}

async function getOf(table: string, key: string): Promise<Uint8Array | null> {
  const env = await api.kvGet(table, key)
  assert.equal(env.ok, true)
  if (!env.ok) throw new Error('get')
  return env.value
}

function assertBytes(value: Uint8Array | null, a: number, b = 0): void {
  assert.deepEqual(value === null ? null : [...value], [...raw(a, b)])
}

/** Holds data writes (and everything queued after them) until the returned function runs. */
function stall(backend: MemoryBackend): () => void {
  let release!: () => void
  const gate = new Promise<void>((resolve) => {
    release = resolve
  })
  backend.onWrite = (kind) => {
    if (kind === 'data') return gate
  }
  return () => {
    backend.onWrite = undefined
    release()
  }
}

describe('facade store', { concurrency: false }, () => {
  test('KV-1 order', async () => {
    fresh()
    const table = await createNone()
    const seeded = [
      ['rel:c:b', 1],
      ['ch:a', 2],
      ['rel:c:a', 3],
      ['Z', 4],
      ['rel:codes', 5],
      ['é', 6],
      ['rel:c:\uE000', 7],
      ['rel:c:\u{10000}', 8],
    ] as const
    const wrote = await api.kvWrite(
      table,
      batch(seeded.map(([key, value]) => put(key, value))),
    )
    assert.deepEqual(wrote, { ok: true, value: null })
    const contacts = ['rel:c:a', 'rel:c:b', 'rel:c:\u{10000}', 'rel:c:\uE000']
    assert.deepEqual(await keysOf(table), ['Z', 'ch:a', ...contacts, 'rel:codes', 'é'])
    assert.deepEqual(await keysOf(table, 'rel:c:'), contacts)
    assert.deepEqual(await keysOf(table, 'nothing'), [])
  })

  test('KV-2 atomic batch', async () => {
    const backend = fresh()
    const table = await createNone()
    assert.deepEqual(await api.kvWrite(table, batch([put('a', 1), put('b', 2), put('p:x', 3)])), { ok: true, value: null })
    await keysOf(table)
    const ops = [put('a', 9), { op: 'del', key: 'b' }, { op: 'delPrefix', prefix: 'p:' }, put('c', 7)]
    for (let after = 0; after <= ops.length; after++) {
      backend.failNextBatch(after)
      assertFail(await api.kvWrite(table, batch(ops)), 'storage-unavailable')
      assert.deepEqual(await keysOf(table), ['a', 'b', 'p:x'], `failing after ${after} ops stores nothing`)
      assertBytes(await getOf(table, 'a'), 1)
      assertBytes(await getOf(table, 'b'), 2)
      assertBytes(await getOf(table, 'p:x'), 3)
      assert.equal(await getOf(table, 'c'), null)
    }
    assert.deepEqual(await api.kvWrite(table, batch(ops)), { ok: true, value: null })
    assert.deepEqual(await keysOf(table), ['a', 'c'])
    assertBytes(await getOf(table, 'a'), 9)
    assertBytes(await getOf(table, 'c'), 7)
  })

  test('KV-3 call order', async () => {
    const backend = fresh()
    const table = await createNone()
    const release = stall(backend)
    const first = api.kvWrite(table, batch([put('a', 1)]))
    const read = api.kvGet(table, 'a')
    const listing = api.kvKeys(table, '')
    const second = api.kvWrite(table, batch([put('a', 2), put('b', 3)]))
    release()
    assert.deepEqual(await first, { ok: true, value: null })
    assert.deepEqual(await second, { ok: true, value: null })
    const seen = await read
    assert.equal(seen.ok, true)
    if (seen.ok) assertBytes(seen.value, 1)
    const listed = await listing
    assert.equal(listed.ok, true)
    if (listed.ok) assert.deepEqual(JSON.parse(listed.value), ['a'])
    assertBytes(await getOf(table, 'a'), 2)
    assert.deepEqual(await keysOf(table), ['a', 'b'])
  })

  test('KV-3 cached keys see an in-flight write', async () => {
    const backend = fresh()
    const table = await createNone([put('a', 1)])
    await keysOf(table)
    const release = stall(backend)
    const writing = api.kvWrite(table, batch([put('b', 2)]))
    const listing = api.kvKeys(table, '')
    release()
    assert.deepEqual(await writing, { ok: true, value: null })
    const listed = await listing
    assert.equal(listed.ok, true)
    if (listed.ok) assert.deepEqual(JSON.parse(listed.value), ['a', 'b'])
  })

  test('KV-4 prefix delete', async () => {
    const backend = fresh()
    const table = await createNone()
    await api.kvWrite(table, batch([put('rel:c:a', 1), put('rel:c:b', 2), put('rel:t:a', 3), put('rel', 4), put('ch:a', 5)]))
    backend.failNextBatch(1)
    assertFail(await api.kvWrite(table, batch([{ op: 'delPrefix', prefix: 'rel:c:' }, put('z', 9)])), 'storage-unavailable')
    assertBytes(await getOf(table, 'rel:c:a'), 1)
    assertBytes(await getOf(table, 'rel:c:b'), 2)
    assert.equal(await getOf(table, 'z'), null)
    assert.deepEqual(await api.kvWrite(table, batch([{ op: 'delPrefix', prefix: 'rel:c:' }])), { ok: true, value: null })
    assert.deepEqual(await keysOf(table), ['ch:a', 'rel', 'rel:t:a'])
    assert.equal(await getOf(table, 'rel:c:a'), null)
    assert.equal(await getOf(table, 'rel:c:b'), null)
    assertBytes(await getOf(table, 'rel:t:a'), 3)
    const ordered = await api.kvWrite(table, batch([put('rel:c:z', 1), { op: 'delPrefix', prefix: 'rel:' }, put('rel:c:y', 2)]))
    assert.deepEqual(ordered, { ok: true, value: null })
    assert.deepEqual(await keysOf(table), ['ch:a', 'rel', 'rel:c:y'])
    assert.deepEqual(await api.kvWrite(table, batch([{ op: 'delPrefix', prefix: '' }])), { ok: true, value: null })
    assert.deepEqual(await keysOf(table), [])
  })

  test('KV-5 locked delete', async () => {
    fresh()
    const table = await createNone([put('a', 1), put('b', 2)])
    assert.deepEqual(await api.vaultWipe(), { ok: true, value: null })
    assertFail(await api.kvKeys(table, ''), 'storage-unavailable')
    const opened = await createNone()
    assert.deepEqual(await keysOf(opened), [])
    assert.equal(await getOf(opened, 'a'), null)
    assert.equal(await getOf(opened, 'b'), null)
  })

  test('KV-6 corrupt read reported', async () => {
    const backend = fresh()
    const table = await createNone([put('a', 1)])
    const [sealedA] = [...backend.raw().data.keys()]
    assert.equal(typeof sealedA, 'string')
    await api.kvWrite(table, batch([put('b', 2)]))
    const stored = backend.raw().data.get(sealedA!)
    assert.ok(stored)
    const flipped = stored.slice()
    flipped[flipped.length - 1]! ^= 0xff
    await backend.put(sealedA!, flipped)
    assertFail(await api.kvGet(table, 'a'), 'storage-damaged')
    assertBytes(await getOf(table, 'b'), 2)
    assert.deepEqual(await api.kvWrite(table, batch([put('a', 3)])), { ok: true, value: null })
    assertBytes(await getOf(table, 'a'), 3)
  })

  test('a name that fails authentication is storage-damaged', async () => {
    const backend = fresh()
    const table = await createNone([put('a', 1)])
    const [sealed] = [...backend.raw().data.keys()]
    assert.ok(sealed)
    const dot = sealed.indexOf('.')
    const value = backend.raw().data.get(sealed)!
    await backend.del(sealed)
    await backend.put(`${sealed.slice(0, dot + 1)}${'A'.repeat(24)}`, value)
    assertFail(await api.kvKeys(table, ''), 'storage-damaged')
  })

  test('KV-7 compare before write', async () => {
    const backend = fresh()
    const table = await createNone()
    assertFail(await api.kvWrite(table, batch([put('a', 1)], b64(1))), 'reloadRequired')
    assert.deepEqual(await keysOf(table), [])
    assert.deepEqual(await api.kvWrite(table, batch([put(wtoken, 1), put('a', 2)])), { ok: true, value: null })
    assertBytes(await getOf(table, wtoken), 1)
    const ops = [put('a', 9), put(wtoken, 5)]
    for (const different of [b64(1, 1), base64urlnopad.encode(Uint8Array.from([1]))]) {
      assertFail(await api.kvWrite(table, batch(ops, different)), 'reloadRequired')
      assertBytes(await getOf(table, 'a'), 2)
      assertBytes(await getOf(table, wtoken), 1)
    }
    const release = stall(backend)
    const first = api.kvWrite(table, batch(ops, b64(1)))
    const stale = api.kvWrite(table, batch([put('a', 3), put('wrong', 4)], b64(1)))
    release()
    assert.deepEqual(await first, { ok: true, value: null })
    assertFail(await stale, 'reloadRequired')
    assertBytes(await getOf(table, 'a'), 9)
    assertBytes(await getOf(table, wtoken), 5)
    assert.equal(await getOf(table, 'wrong'), null)
    assert.deepEqual(await keysOf(table), ['a', wtoken])
    assert.deepEqual(await api.kvWrite(table, batch([put('b', 2)])), { ok: true, value: null })
    assertBytes(await getOf(table, 'b'), 2)
  })

  test('wtoken seal is deterministic and other values are not', async () => {
    const backend = fresh()
    const table = await createNone()
    await api.kvWrite(table, batch([put(wtoken, 1)]))
    const [first] = [...backend.raw().data.values()]
    assert.equal(first?.length, 12 + 2 + 16)
    await api.kvWrite(table, batch([put(wtoken, 1)]))
    const [second] = [...backend.raw().data.values()]
    assert.deepEqual(second ? [...second] : [], first ? [...first] : [])
    await api.kvWrite(table, batch([put(wtoken, 2)]))
    const [third] = [...backend.raw().data.values()]
    assert.notDeepEqual(third ? [...third] : [], first ? [...first] : [])
    await api.kvWrite(table, batch([put('a', 1)]))
    await api.kvWrite(table, batch([put('a', 1)]))
    const withA = [...backend.raw().data.values()].map((v) => [...v])
    await api.kvWrite(table, batch([put('a', 1)]))
    const again = [...backend.raw().data.values()].map((v) => [...v])
    assert.equal(again.length, 2)
    const unchanged = again.filter((v) => withA.some((old) => old.length === v.length && old.every((b, i) => b === v[i])))
    assert.equal(unchanged.length, 1)
  })

  test('delPrefix stops when another writer changed the table', async () => {
    const backend = fresh()
    const table = await createNone([put('rel:a', 1), put('keep', 2)])
    await keysOf(table)
    const [sealed] = [...backend.raw().data.keys()]
    assert.ok(sealed)
    const tag = sealed.slice(0, sealed.indexOf('.'))
    await backend.put(`${tag}.extraextraextra`, Uint8Array.of(1, 2, 3))
    assertFail(await api.kvWrite(table, batch([{ op: 'delPrefix', prefix: 'rel:' }])), 'reloadRequired')
    assertBytes(await getOf(table, 'rel:a'), 1)
    assertBytes(await getOf(table, 'keep'), 2)
  })

  test('delPrefix right after an unawaited put removes that put', async () => {
    const backend = fresh()
    const table = await createNone([put('keep', 1)])
    await keysOf(table)
    const release = stall(backend)
    const first = api.kvWrite(table, batch([put('rel:a', 2)]))
    const second = api.kvWrite(table, batch([{ op: 'delPrefix', prefix: 'rel:' }]))
    release()
    assert.deepEqual(await first, { ok: true, value: null })
    assert.deepEqual(await second, { ok: true, value: null })
    assert.deepEqual(await keysOf(table), ['keep'])
    assert.equal(await getOf(table, 'rel:a'), null)
  })

  test('a failed write leaves no name in the cached key list', async () => {
    const backend = fresh()
    const table = await createNone([put('a', 1)])
    await keysOf(table)
    backend.failNextBatch(1)
    assertFail(await api.kvWrite(table, batch([put('b', 2)])), 'storage-unavailable')
    assert.deepEqual(await keysOf(table), ['a'])
    assert.deepEqual(await api.kvWrite(table, batch([put('c', 3)])), { ok: true, value: null })
    assert.deepEqual(await keysOf(table), ['a', 'c'])
  })

  test('quota failure is storage-quota and stores nothing', async () => {
    const backend = fresh()
    const table = await createNone([put('a', 1)])
    backend.writeBatch = () => Promise.reject(Object.assign(new Error('full'), { name: 'QuotaExceededError' }))
    assertFail(await api.kvWrite(table, batch([put('b', 2)])), 'storage-quota')
    assertBytes(await getOf(table, 'a'), 1)
    assert.equal(await getOf(table, 'b'), null)
  })

  test('none vault create, unlock, relock, wipe and old handles', async () => {
    fresh()
    assert.deepEqual(await api.vaultStatus(), { ok: true, value: null })
    const first = await createNone([put('a', 4)])
    const status = await api.vaultStatus()
    assert.equal(status.ok, true)
    if (status.ok && status.value) assert.deepEqual(JSON.parse(status.value), { choice: { kind: 'none' }, waitUntil: 0 })
    assertBytes(await getOf(first, 'a'), 4)
    assertFail(await api.vaultCreate(none, '[]'), 'identity-exists')
    assertBytes(await getOf(first, 'a'), 4)
    assert.deepEqual(await api.vaultVerify(none), { ok: true, value: null })
    assert.deepEqual(await api.vaultRelock(none), { ok: true, value: null })
    assertBytes(await getOf(first, 'a'), 4)
    const second = await api.vaultUnlock(none)
    assert.equal(second.ok, true)
    if (!second.ok) return
    assert.notEqual(second.value, first)
    assertFail(await api.kvGet(first, 'a'), 'storage-unavailable')
    assertBytes(await getOf(second.value, 'a'), 4)
    assert.deepEqual(await api.vaultWipe(), { ok: true, value: null })
    assertFail(await api.kvGet(second.value, 'a'), 'storage-unavailable')
    assert.deepEqual(await api.vaultStatus(), { ok: true, value: null })
  })

  test('pin vault create, wrong pin, verify, relock', async () => {
    fresh()
    const pin = '135790'
    const other = '246801'
    const created = await api.vaultCreate(JSON.stringify({ kind: 'pin', pin }), JSON.stringify([put('a', 6)]))
    assert.equal(created.ok, true)
    if (!created.ok) return
    const weak = await api.vaultRelock(JSON.stringify({ kind: 'pin', pin: '123456' }))
    assertFail(weak, 'weak-pin')
    assert.equal(JSON.stringify(weak).includes('123456'), false)
    const wrong = await api.vaultVerify(JSON.stringify({ kind: 'pin', pin: other }))
    assertFail(wrong, 'wrong-pin')
    assert.equal(JSON.stringify(wrong).includes(other), false)
    assertBytes(await getOf(created.value, 'a'), 6)
    assert.deepEqual(await api.vaultVerify(JSON.stringify({ kind: 'pin', pin })), { ok: true, value: null })
    assert.deepEqual(await api.vaultRelock(JSON.stringify({ kind: 'pin', pin: other })), { ok: true, value: null })
    assertBytes(await getOf(created.value, 'a'), 6)
    const unlocked = await api.vaultUnlock(JSON.stringify({ kind: 'pin', pin: other }))
    assert.equal(unlocked.ok, true)
    if (!unlocked.ok) return
    assertFail(await api.kvGet(created.value, 'a'), 'storage-unavailable')
    assertBytes(await getOf(unlocked.value, 'a'), 6)
    const missed = await api.vaultUnlock(JSON.stringify({ kind: 'pin', pin }))
    assertFail(missed, 'wrong-pin')
    assertBytes(await getOf(unlocked.value, 'a'), 6)
  })

  test('a failed create does not leave a vault or the initial keys', async () => {
    const backend = fresh()
    backend.failNextBatch(0)
    assertFail(await api.vaultCreate(none, JSON.stringify([put('a', 1)])), 'storage-unavailable')
    assert.deepEqual(await api.vaultStatus(), { ok: true, value: null })
    const table = await createNone()
    assert.deepEqual(await keysOf(table), [])
  })

  test('startCreate and startGet handles are single use', async () => {
    fresh()
    assert.equal('useTestBackend' in api, false)
    const supported = await api.vaultPasskeySupported()
    assert.deepEqual(supported, { ok: true, value: false })
    const created = api.startCreate()
    const got = api.startGet()
    assert.equal(typeof created, 'string')
    assert.equal(typeof got, 'string')
    assert.equal(created.includes('ok'), false)
    assertFail(await api.vaultUnlock(JSON.stringify({ kind: 'passkey', ceremony: created })), 'invalid-choice')
    assertFail(await api.vaultCreate(JSON.stringify({ kind: 'passkey', ceremony: created }), '[]'), 'prf-unsupported')
    assertFail(await api.vaultCreate(JSON.stringify({ kind: 'passkey', ceremony: created }), '[]'), 'invalid-choice')
    assertFail(await api.vaultVerify(JSON.stringify({ kind: 'passkey', ceremony: got })), 'prf-unsupported')
    assertFail(await api.vaultUnlock(JSON.stringify({ kind: 'passkey', ceremony: got })), 'invalid-choice')
    assertFail(await api.vaultUnlock(JSON.stringify({ kind: 'passkey', ceremony: 'missing' })), 'invalid-choice')
  })

  test('envelopes carry only ok and value or ok and code', async () => {
    fresh()
    const table = await createNone()
    assert.deepEqual(await api.kvGet(table, 'missing'), { ok: true, value: null })
    assertFail(await api.kvGet(table, 1), 'bad-input')
    assertFail(await api.kvGet('no-such-handle', 'a'), 'storage-unavailable')
    assertFail(await api.kvGet(1, 'a'), 'bad-input')
    assertFail(await api.kvKeys(table, 1), 'bad-input')
    assertFail(await api.kvWrite(table, '{'), 'bad-input')
    assertFail(await api.kvWrite(table, JSON.stringify({ ops: [{ op: 'put', key: 'a', value: '@@@' }], expect: null })), 'bad-input')
    assertFail(await api.kvWrite(table, JSON.stringify({ ops: [{ op: 'nope' }], expect: null })), 'bad-input')
    assertFail(await api.vaultCreate('{', '[]'), 'bad-input')
    assertFail(await api.vaultCreate(JSON.stringify({ kind: 'pin' }), '[]'), 'bad-input')
    assertFail(await api.vaultCreate(JSON.stringify({ kind: 'password' }), '[]'), 'invalid-choice')
    assertFail(await api.vaultUnlock(JSON.stringify({ kind: 'pin', pin: '135790' })), 'not-allowed')
  })

  test('vaultLock drops the session; the old handle fails and unlock gives a new one', async () => {
    fresh()
    const table = await createNone([put('a', 4)])
    assert.deepEqual(await api.vaultLock(table), { ok: true, value: null })
    assertFail(await api.kvGet(table, 'a'), 'storage-unavailable')
    assertFail(await api.kvKeys(table, ''), 'storage-unavailable')
    assertFail(await api.kvWrite(table, batch([put('b', 1)])), 'storage-unavailable')
    assertFail(await api.vaultLock(table), 'storage-unavailable')
    const again = await api.vaultUnlock(none)
    assert.equal(again.ok, true)
    if (!again.ok) return
    assert.notEqual(again.value, table)
    assertBytes(await getOf(again.value, 'a'), 4)
  })

  test('vaultLock and vaultWipe forget every identity handle', async () => {
    const words = 'leader monkey parrot ring guide accident before fence cannon height naive bean'
    const handleOf = async () => {
      const derived = await api.deriveIdentity(words)
      assert.equal(derived.ok, true)
      if (!derived.ok) throw new Error('derive failed')
      return (JSON.parse(derived.value) as { handle: string }).handle
    }
    fresh()
    const beforeLock = await handleOf()
    assert.deepEqual(await api.vaultLock(await createNone()), { ok: true, value: null })
    assertFail(await api.forgetIdentity(beforeLock), 'bad-input')
    const beforeWipe = await handleOf()
    assert.deepEqual(await api.vaultWipe(), { ok: true, value: null })
    assertFail(await api.forgetIdentity(beforeWipe), 'bad-input')
  })

  test('vaultLock rejects a bad or foreign handle and keeps the session', async () => {
    fresh()
    const table = await createNone([put('a', 4)])
    assertFail(await api.vaultLock(''), 'bad-input')
    assertFail(await api.vaultLock(42), 'bad-input')
    assertFail(await api.vaultLock('nope'), 'storage-unavailable')
    assertBytes(await getOf(table, 'a'), 4)
  })

  test('meta entries are plain bytes readable with no vault and while locked', async () => {
    const backend = fresh()
    assert.deepEqual(await api.metaGet('schema'), { ok: true, value: null })
    const table = await createNone()
    const snapshot = Uint8Array.from([7, 8, 9])
    assert.deepEqual(await api.metaPutSnapshot(snapshot), { ok: true, value: null })
    assert.deepEqual(await api.vaultLock(table), { ok: true, value: null })
    assert.deepEqual(await api.metaGet('snapshot'), { ok: true, value: snapshot })
    assert.deepEqual(backend.raw().meta.get('meta:snapshot'), snapshot)
    assert.deepEqual(await api.metaPutSnapshot(Uint8Array.from([1])), { ok: true, value: null })
    assert.deepEqual(await api.metaGet('snapshot'), { ok: true, value: Uint8Array.from([1]) })
    assert.deepEqual(await api.metaDeleteSnapshot(), { ok: true, value: null })
    assert.deepEqual(await api.metaGet('snapshot'), { ok: true, value: null })
    assert.deepEqual(await api.metaDeleteSnapshot(), { ok: true, value: null })
  })

  test('new vault commits the lock, domain format and encrypted initial records together', async () => {
    const backend = fresh()
    const schema = new TextEncoder().encode('1')
    const initial = JSON.stringify([put('a', 4)])
    backend.failNextBatch(1)
    assertFail(await api.vaultCreate(none, initial, schema), 'storage-unavailable')
    assert.deepEqual(backend.raw().lock, {})
    assert.equal(backend.raw().data.size, 0)
    assert.equal(backend.raw().meta.size, 0)

    const created = await api.vaultCreate(none, initial, schema)
    if (!created.ok) assert.fail(created.code)
    assert.deepEqual(await api.metaGet('schema'), { ok: true, value: schema })
    assert.deepEqual(await api.metaHasData(), { ok: true, value: true })
    assertBytes(await getOf(created.value, 'a'), 4)
  })

  test('a migration copy contains the original ciphertext under its sealed name and opens only when unlocked', async () => {
    const backend = fresh()
    const table = await createNone([put('private-name', 9)])
    const capture = await api.metaCaptureSnapshot('["private-name"]')
    if (!capture.ok) assert.fail(capture.code)
    const expected = Object.fromEntries([...backend.raw().data.entries()].map(([key, bytes]) => [key, Buffer.from(bytes).toString('base64url')]))
    assert.deepEqual(JSON.parse(capture.value), expected)
    const sealed = new TextEncoder().encode(capture.value)
    assert.deepEqual(await api.metaPutSnapshot(sealed), { ok: true, value: null })
    assert.deepEqual(await api.metaMigrate(JSON.stringify([put('private-name', 7), put('added', 1)]), new TextEncoder().encode('2')), { ok: true, value: null })
    await api.vaultLock(table)
    assertFail(await api.metaOpenSnapshot(capture.value), 'storage-unavailable')
    assert.deepEqual(await api.metaGet('snapshot'), { ok: true, value: sealed })

    assert.equal((await api.vaultStatus()).ok, true)
    const unlocked = await api.vaultUnlock(none)
    if (!unlocked.ok) assert.fail(unlocked.code)
    assert.deepEqual(await api.metaOpenSnapshot(capture.value), { ok: true, value: JSON.stringify({ 'private-name': b64(9) }) })
    assert.deepEqual(await api.metaRestoreSnapshot(capture.value, '["added"]', new TextEncoder().encode('1')), { ok: true, value: null })
    assert.deepEqual(Object.fromEntries([...backend.raw().data.entries()].map(([key, bytes]) => [key, Buffer.from(bytes).toString('base64url')])), expected)
    assertBytes(await getOf(unlocked.value, 'private-name'), 9)
    assert.deepEqual(await keysOf(unlocked.value), ['private-name'])
  })

  test('meta calls reject bad input', async () => {
    fresh()
    assertFail(await api.metaGet('other'), 'bad-input')
    assertFail(await api.metaGet(1), 'bad-input')
    assertFail(await api.metaPutSnapshot('x'), 'bad-input')
    assertFail(await api.metaPutSnapshot(null), 'bad-input')
    const table = await createNone()
    assertFail(await api.metaMigrate('not json', Uint8Array.from([1])), 'bad-input')
    assertFail(await api.metaMigrate('[]', 'x'), 'bad-input')
    assertFail(await api.metaMigrate('{}', Uint8Array.from([1])), 'bad-input')
    assert.deepEqual(await keysOf(table), [])
  })

  test('metaMigrate writes the ops and the schema in one transaction', async () => {
    const backend = fresh()
    const table = await createNone()
    assert.deepEqual(await api.kvWrite(table, batch([put('a', 1), put('b', 2)])), { ok: true, value: null })
    const ops = [put('a', 9), { op: 'del', key: 'b' }, put('c', 7)]
    const schema = new TextEncoder().encode('2')
    for (let after = 0; after <= ops.length; after++) {
      backend.failNextBatch(after)
      assertFail(await api.metaMigrate(JSON.stringify(ops), schema), 'storage-unavailable')
      assert.deepEqual(await api.metaGet('schema'), { ok: true, value: null }, `failing after ${after} ops keeps the schema`)
      assert.deepEqual(await keysOf(table), ['a', 'b'])
      assertBytes(await getOf(table, 'a'), 1)
    }
    assert.deepEqual(await api.metaMigrate(JSON.stringify(ops), schema), { ok: true, value: null })
    assert.deepEqual(await api.metaGet('schema'), { ok: true, value: schema })
    assert.deepEqual(await keysOf(table), ['a', 'c'])
    assertBytes(await getOf(table, 'a'), 9)
  })

  test('metaMigrate while locked is storage-unavailable and stores nothing', async () => {
    fresh()
    const table = await createNone()
    await api.vaultLock(table)
    assertFail(await api.metaMigrate('[]', Uint8Array.from([1])), 'storage-unavailable')
    assert.deepEqual(await api.metaGet('schema'), { ok: true, value: null })
  })

  test('a quota failure on the snapshot keeps the old snapshot', async () => {
    const backend = fresh()
    await createNone()
    const old = Uint8Array.from([5, 5])
    assert.deepEqual(await api.metaPutSnapshot(old), { ok: true, value: null })
    const real = backend.writeMeta.bind(backend)
    backend.writeMeta = () => Promise.reject(Object.assign(new Error('full'), { name: 'QuotaExceededError' }))
    assertFail(await api.metaPutSnapshot(Uint8Array.from([6])), 'storage-quota')
    backend.writeMeta = real
    assert.deepEqual(await api.metaGet('snapshot'), { ok: true, value: old })
  })

  test('a storage failure on a meta read is storage-unavailable', async () => {
    const backend = fresh()
    backend.failNext('readMeta')
    assertFail(await api.metaGet('schema'), 'storage-unavailable')
    backend.failNext('writeMeta')
    assertFail(await api.metaPutSnapshot(Uint8Array.from([1])), 'storage-unavailable')
  })

  test('wipe removes the meta entries', async () => {
    fresh()
    const table = await createNone()
    await api.metaPutSnapshot(Uint8Array.from([1]))
    await api.metaMigrate('[]', Uint8Array.from([50]))
    assert.deepEqual(await api.vaultWipe(), { ok: true, value: null })
    assert.deepEqual(await api.metaGet('snapshot'), { ok: true, value: null })
    assert.deepEqual(await api.metaGet('schema'), { ok: true, value: null })
    assertFail(await api.kvGet(table, 'a'), 'storage-unavailable')
  })
})
