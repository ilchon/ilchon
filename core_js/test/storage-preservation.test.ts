import assert from 'node:assert/strict'
import { createHash } from 'node:crypto'
import { readFileSync } from 'node:fs'
import { test } from 'node:test'
import { api, useTestBackend, type Envelope } from '../src/facade.ts'
import { memoryBackend } from '../src/store/backend.ts'
import { compareStorageSnapshots, storageFingerprint } from './storage-preservation.ts'

const publicKeys = ['1'.repeat(64), '2'.repeat(64)]
const fixtureUrl = new URL('../../spec/store_v1/store_v1.json', import.meta.url)
const fixture = JSON.parse(readFileSync(fixtureUrl, 'utf8')) as Record<string, string>
const none = JSON.stringify({ kind: 'none' })
const noLock = () => import('../src/vault/no-lock.ts')

function value<T>(envelope: Envelope<T>): T {
  assert.equal(envelope.ok, true)
  if (!envelope.ok) throw new Error(envelope.code)
  return envelope.value
}

test('the complete format 1 sample has its frozen digest', () => {
  assert.equal(createHash('sha256').update(readFileSync(fixtureUrl)).digest('hex'), '1ff615cde889f754a71e642d1f7258fb448342a3147e2df8e098fa8c0d4932e9')
})

test('contact order does not change the public-key digest and reports contain no public keys', async () => {
  const before = await storageFingerprint(32, publicKeys)
  const after = await storageFingerprint(32, [...publicKeys].reverse())
  assert.equal(before.contactPublicKeysSha256, createHash('sha256').update([...publicKeys].sort().join('\n')).digest('hex'))
  assert.equal(compareStorageSnapshots(before, after).preserved, true)
  for (const key of publicKeys) assert.equal(JSON.stringify(before).includes(key), false)
})

test('the comparison detects lost keys and changed contacts even when the contact count stays equal', async () => {
  const before = await storageFingerprint(32, publicKeys)
  assert.equal(compareStorageSnapshots(before, await storageFingerprint(31, publicKeys)).preserved, false)
  assert.equal(compareStorageSnapshots(before, await storageFingerprint(32, [publicKeys[0], '3'.repeat(64)])).preserved, false)
  assert.equal(compareStorageSnapshots(before, await storageFingerprint(32, [publicKeys[0]])).preserved, false)
  await assert.rejects(storageFingerprint(-1, publicKeys))
  await assert.rejects(storageFingerprint(32, ['not a public key']))
})

test('two fresh facade instances open the same store without losing a key or contact', async () => {
  const backend = memoryBackend()
  useTestBackend(backend, noLock)
  const seedTable = value(await api.vaultCreate(none, JSON.stringify(
    Object.entries(fixture).filter(([key]) => !key.startsWith('meta:')).map(([key, bytes]) => ({ op: 'put', key, value: bytes })),
  )))
  value(await api.metaMigrate('[]', Buffer.from(fixture['meta:schema'], 'base64url')))
  const storedData = backend.raw().data
  value(await api.vaultLock(seedTable))

  let destructiveCalls = 0
  for (const name of ['destroy', 'clearData', 'delRange', 'del'] as const) {
    const original = backend[name].bind(backend) as (...args: unknown[]) => Promise<void>
    Object.assign(backend, { [name]: (...args: unknown[]) => { destructiveCalls++; return original(...args) } })
  }
  const writeBatch = backend.writeBatch.bind(backend)
  backend.writeBatch = (batch) => {
    destructiveCalls += batch.ops.filter((op) => op.op === 'del').length
    return writeBatch(batch)
  }
  useTestBackend(backend, noLock)
  value(await api.vaultStatus())
  const table = value(await api.vaultUnlock(none))
  assert.deepEqual(backend.raw().data, storedData)

  const capture = async (handle: string) => {
    const raw = backend.raw()
    const count = raw.data.size + raw.meta.size + Object.values(raw.lock).filter((entry) => entry !== undefined).length
    const names = JSON.parse(value(await api.kvKeys(handle, 'rel:c:'))) as string[]
    const keys = await Promise.all(names.map(async (key) => {
      const record = value(await api.kvGet(handle, key))
      assert.ok(record)
      return (JSON.parse(new TextDecoder().decode(record)) as { pubkey: string }).pubkey
    }))
    return storageFingerprint(count, keys)
  }
  const before = await capture(table)
  assert.equal(destructiveCalls, 0)
  value(await api.vaultLock(table))
  useTestBackend(backend, noLock)
  value(await api.vaultStatus())
  const reopened = value(await api.vaultUnlock(none))
  assert.equal(compareStorageSnapshots(before, await capture(reopened)).preserved, true)
  assert.deepEqual(backend.raw().data, storedData)
  assert.equal(destructiveCalls, 0)
})
