import assert from 'node:assert/strict'
import { mock, test } from 'node:test'
import { base64urlnopad } from '@scure/base'
import { bytesToHex, hexToBytes, verifyEvent, type NostrEvent } from 'applesauce-core/helpers/event'
import { generateSecretKey, getPublicKey } from 'applesauce-core/helpers/keys'
import { PrivateKeySigner } from 'applesauce-signers'
import { utf8ToBytes } from '@noble/hashes/utils.js'
import { api, useTestBackend, type Envelope } from './facade'
import { LIST_KIND, listDOf, listEventIsMine, listPubkeyOf, listSecretOf, sealList } from './list_crypto'
import { LIST_RELAYS, MAX_FUTURE_SECONDS, RECORD_BYTES, useTestRelayTimes, type ListRelayUrl, type RelayRecordEntry } from './records'
import { secretFromMnemonic } from './seed'
import { memoryBackend, type MemoryBackend } from './store/backend'

const noLock = () => import('./vault/no-lock')
const none = JSON.stringify({ kind: 'none' })
const WORDS_A = 'leader monkey parrot ring guide accident before fence cannon height naive bean'
const SECRET_A = secretFromMnemonic(WORDS_A)
const PUBKEY_A = getPublicKey(hexToBytes(SECRET_A))
const BASE_NOW = 1_767_225_600

function fresh(): MemoryBackend {
  const backend = memoryBackend()
  useTestBackend(backend, noLock)
  return backend
}

function b64Json(value: unknown): string {
  return base64urlnopad.encode(utf8ToBytes(JSON.stringify(value)))
}

function idRecordOp(words: string, pubkey: string, createdAtS = BASE_NOW) {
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

function assertOk<T>(env: Envelope<T>): T {
  assert.equal(env.ok, true, env.ok ? '' : `expected ok, got ${env.code}`)
  return env.value
}

function assertFail(env: Envelope<unknown>, code: string): void {
  assert.equal(env.ok, false)
  if (!env.ok) assert.equal(env.code, code)
}

function assertNoSecretLeak(envelope: Envelope<unknown>, accountSecretHex: string): void {
  const serialized = JSON.stringify(envelope)
  const accountBytes = hexToBytes(accountSecretHex)
  const listBytes = listSecretOf(accountSecretHex)
  const listHex = bytesToHex(listBytes)
  for (const forbidden of [
    accountSecretHex,
    accountSecretHex.toUpperCase(),
    base64urlnopad.encode(accountBytes),
    listHex,
    listHex.toUpperCase(),
    base64urlnopad.encode(listBytes),
  ]) {
    assert.equal(serialized.includes(forbidden), false)
  }
}

function paddedBytes(text: string): Uint8Array {
  const raw = utf8ToBytes(text)
  const padded = new Uint8Array(RECORD_BYTES)
  padded.fill(0x20)
  padded.set(raw)
  return padded
}

async function makeSealedCopy(secretHex: string, bodyText: string, createdAt: number, pad = true): Promise<NostrEvent> {
  const payload = pad ? new TextDecoder('utf-8').decode(paddedBytes(bodyText)) : bodyText
  return sealList(secretHex, payload, createdAt)
}

async function makeCorruptSignedCopy(secretHex: string, createdAt: number): Promise<NostrEvent> {
  const listSigner = new PrivateKeySigner(listSecretOf(secretHex))
  const otherPubkey = getPublicKey(generateSecretKey())
  const content = await listSigner.nip44.encrypt(otherPubkey, 'x'.repeat(RECORD_BYTES))
  return listSigner.signEvent({
    kind: LIST_KIND,
    created_at: createdAt,
    tags: [['d', listDOf(secretHex)]],
    content,
  })
}

async function makeForeignSignedCopy(secretHex: string, createdAt: number, signerSecret = generateSecretKey()): Promise<NostrEvent> {
  const otherSigner = new PrivateKeySigner(signerSecret)
  const otherPubkey = await otherSigner.getPublicKey()
  const content = await otherSigner.nip44.encrypt(otherPubkey, ' '.repeat(RECORD_BYTES))
  return otherSigner.signEvent({
    kind: LIST_KIND,
    created_at: createdAt,
    tags: [['d', listDOf(secretHex)]],
    content,
  })
}

type RelayMode = 'normal' | 'silent-req' | 'silent-event' | 'ok-false' | 'error' | 'closed' | 'close-before-eose'

type RelayConfig = {
  mode: RelayMode
  events: NostrEvent[]
  rawEvents?: unknown[]
  extraMessages?: string[]
}

function matchesFilter(event: NostrEvent, filter: Record<string, unknown>): boolean {
  if (Array.isArray(filter.kinds) && !filter.kinds.includes(event.kind)) return false
  if (Array.isArray(filter.authors) && !filter.authors.includes(event.pubkey)) return false
  if (Array.isArray(filter['#d'])) {
    const dValues = event.tags.filter((t) => t[0] === 'd').map((t) => t[1])
    if (!filter['#d'].some((v) => typeof v === 'string' && dValues.includes(v))) return false
  }
  return true
}

class FakeRelayNetwork {
  readonly relays = new Map<string, RelayConfig>()
  readonly receivedEvents: Array<{ url: string; event: NostrEvent }> = []
  readonly closeFrames: Array<{ url: string; subId: string }> = []
  reqCount = 0
  eventCount = 0
  socketsCreated = 0
  socketsClosed = 0
  private reqWaiters: Array<{ target: number; resolve: () => void }> = []
  private eventWaiters: Array<{ target: number; resolve: () => void }> = []

  constructor() {
    for (const url of LIST_RELAYS) {
      this.relays.set(url, { mode: 'normal', events: [] })
    }
  }

  config(url: ListRelayUrl): RelayConfig {
    return this.relays.get(url)!
  }

  setMode(url: ListRelayUrl, mode: RelayMode): void {
    this.config(url).mode = mode
  }

  seed(url: ListRelayUrl, ...events: NostrEvent[]): void {
    this.config(url).events.push(...events)
  }

  seedAll(...events: NostrEvent[]): void {
    for (const url of LIST_RELAYS) this.seed(url, ...events)
  }

  resetCounts(): void {
    this.reqCount = 0
    this.eventCount = 0
    this.socketsCreated = 0
    this.socketsClosed = 0
    this.closeFrames.length = 0
  }

  waitForRequests(target: number): Promise<void> {
    if (this.reqCount >= target) return Promise.resolve()
    return new Promise((resolve) => this.reqWaiters.push({ target, resolve }))
  }

  waitForEvents(target: number): Promise<void> {
    if (this.eventCount >= target) return Promise.resolve()
    return new Promise((resolve) => this.eventWaiters.push({ target, resolve }))
  }

  private notifyReq(): void {
    this.reqCount++
    this.reqWaiters = this.reqWaiters.filter((w) => {
      if (this.reqCount >= w.target) {
        w.resolve()
        return false
      }
      return true
    })
  }

  private notifyEvent(): void {
    this.eventCount++
    this.eventWaiters = this.eventWaiters.filter((w) => {
      if (this.eventCount >= w.target) {
        w.resolve()
        return false
      }
      return true
    })
  }

  createWebSocketClass(): typeof WebSocket {
    const net = this
    class FakeWebSocket {
      static readonly CONNECTING = 0
      static readonly OPEN = 1
      static readonly CLOSING = 2
      static readonly CLOSED = 3

      readyState = FakeWebSocket.CONNECTING
      onopen: (() => void) | null = null
      onmessage: ((message: { data: string }) => void) | null = null
      onerror: ((event: Event) => void) | null = null
      onclose: ((event: CloseEvent) => void) | null = null

      constructor(readonly url: string) {
        net.socketsCreated++
        const cfg = net.relays.get(url) ?? { mode: 'error', events: [] }
        queueMicrotask(() => {
          if (this.readyState === FakeWebSocket.CLOSED) return
          if (cfg.mode === 'error') {
            this.readyState = FakeWebSocket.CLOSED
            this.onerror?.(new Event('error'))
            return
          }
          this.readyState = FakeWebSocket.OPEN
          this.onopen?.()
        })
      }

      send(raw: string): void {
        if (this.readyState !== FakeWebSocket.OPEN) throw new Error('socket not open')
        const frame = JSON.parse(raw) as unknown[]
        const cfg = net.relays.get(this.url)!
        if (frame[0] === 'CLOSE' && typeof frame[1] === 'string') {
          net.closeFrames.push({ url: this.url, subId: frame[1] })
          return
        }
        if (frame[0] === 'REQ' && typeof frame[1] === 'string') {
          const subId = frame[1]
          const filter = (frame[2] ?? {}) as Record<string, unknown>
          net.notifyReq()
          if (cfg.mode === 'closed') {
            this.onmessage?.({ data: JSON.stringify(['CLOSED', subId, 'restricted']) })
            return
          }
          if (cfg.extraMessages) {
            for (const msg of cfg.extraMessages) {
              this.onmessage?.({ data: msg })
            }
          }
          if (cfg.rawEvents) {
            for (const ev of cfg.rawEvents) {
              this.onmessage?.({ data: JSON.stringify(['EVENT', subId, ev]) })
            }
          } else {
            const matched = cfg.events
              .filter((ev) => matchesFilter(ev, filter))
              .sort((a, b) => b.created_at - a.created_at)
            const limit = typeof filter.limit === 'number' ? filter.limit : matched.length
            for (const ev of matched.slice(0, limit)) {
              this.onmessage?.({ data: JSON.stringify(['EVENT', subId, ev]) })
            }
          }
          if (cfg.mode === 'silent-req') return
          if (cfg.mode === 'close-before-eose') {
            this.readyState = FakeWebSocket.CLOSED
            this.onclose?.(new CloseEvent('close', { wasClean: true }))
            return
          }
          this.onmessage?.({ data: JSON.stringify(['EOSE', subId]) })
          return
        }
        if (frame[0] === 'EVENT') {
          const event = frame[1] as NostrEvent
          net.receivedEvents.push({ url: this.url, event })
          net.notifyEvent()
          if (cfg.mode === 'silent-event') return
          if (cfg.mode === 'ok-false') {
            this.onmessage?.({ data: JSON.stringify(['OK', event.id, false, 'rejected']) })
            return
          }
          cfg.events.push(event)
          this.onmessage?.({ data: JSON.stringify(['OK', event.id, true, '']) })
        }
      }

      close(): void {
        if (this.readyState === FakeWebSocket.CLOSED) return
        this.readyState = FakeWebSocket.CLOSED
        net.socketsClosed++
      }
    }
    return FakeWebSocket as unknown as typeof WebSocket
  }
}

async function withFakeRelays<T>(work: (net: FakeRelayNetwork) => Promise<T>): Promise<T> {
  const original = globalThis.WebSocket
  const net = new FakeRelayNetwork()
  globalThis.WebSocket = net.createWebSocketClass()
  try {
    return await work(net)
  } finally {
    globalThis.WebSocket = original
  }
}

async function deriveHandle(words: string): Promise<string> {
  const parsed = JSON.parse(assertOk(await api.deriveIdentity(words))) as { handle: string; pubkey: string }
  return parsed.handle
}

test('fetchRecords and publishRecords with no unlocked vault fail not-allowed', async () => {
  fresh()
  const payload = base64urlnopad.encode(utf8ToBytes('{"contacts":[]}'))
  const targets = JSON.stringify([LIST_RELAYS[0]])

  await withFakeRelays(async () => {
    const fetchEnv = await api.fetchRecords()
    assertFail(fetchEnv, 'not-allowed')
    assertNoSecretLeak(fetchEnv, SECRET_A)

    const pubEnv = await api.publishRecords(payload, BASE_NOW, targets)
    assertFail(pubEnv, 'not-allowed')
    assertNoSecretLeak(pubEnv, SECRET_A)

    await openVault([])
    assertFail(await api.fetchRecords(), 'not-allowed')
    assertFail(await api.publishRecords(payload, BASE_NOW, targets), 'not-allowed')
  })
})

test('L-4 round trip: publish, then fetchRecords and fetchRecordsFor read back exact padded 32,768 bytes', async () => {
  fresh()
  await openVaultFor(WORDS_A, PUBKEY_A)
  const handle = await deriveHandle(WORDS_A)
  const listJson = JSON.stringify({ v: 1, contacts: [{ name: '\uAE40\uCCA0\uC218', pk: 'aa'.repeat(32) }] })
  const expectedPadded = paddedBytes(listJson)
  const expectedB64 = base64urlnopad.encode(expectedPadded)

  mock.timers.enable({ apis: ['setTimeout', 'Date'], now: BASE_NOW * 1000 })
  try {
    await withFakeRelays(async (net) => {
      const initialEnv = await api.fetchRecords()
      const initial = JSON.parse(assertOk(initialEnv)) as RelayRecordEntry[]
      assert.equal(initial.length, LIST_RELAYS.length)
      assert.deepEqual(
        initial.map((e) => e.url),
        [...LIST_RELAYS],
      )
      assert.ok(initial.every((e) => e.answered && e.body === null && e.created_at === null))
      assert.equal(net.closeFrames.length, LIST_RELAYS.length)
      assertNoSecretLeak(initialEnv, SECRET_A)

      const pubEnv = await api.publishRecords(
        base64urlnopad.encode(utf8ToBytes(listJson)),
        BASE_NOW,
        JSON.stringify(LIST_RELAYS),
      )
      const accepted = JSON.parse(assertOk(pubEnv)) as string[]
      assert.deepEqual(accepted, [...LIST_RELAYS])
      assertNoSecretLeak(pubEnv, SECRET_A)

      const fetchedEnv = await api.fetchRecords()
      const entries = JSON.parse(assertOk(fetchedEnv)) as RelayRecordEntry[]
      for (let i = 0; i < LIST_RELAYS.length; i++) {
        assert.equal(entries[i].url, LIST_RELAYS[i])
        assert.equal(entries[i].answered, true)
        assert.equal(entries[i].created_at, BASE_NOW)
        assert.equal(entries[i].body, expectedB64)
        assert.deepEqual(base64urlnopad.decode(entries[i].body!), expectedPadded)
        assert.equal(base64urlnopad.decode(entries[i].body!).length, RECORD_BYTES)
      }
      assertNoSecretLeak(fetchedEnv, SECRET_A)

      const fetchedForEnv = await api.fetchRecordsFor(handle)
      const fetchedFor = JSON.parse(assertOk(fetchedForEnv)) as { body: string | null }
      assert.equal(fetchedFor.body, expectedB64)
      assert.deepEqual(base64urlnopad.decode(fetchedFor.body!), expectedPadded)
      assertNoSecretLeak(fetchedForEnv, SECRET_A)
    })
  } finally {
    mock.timers.reset()
    await api.forgetIdentity(handle)
  }
})

test('H-1: published event uses list key, kind 30078, single d tag, and never reveals account pubkey', async () => {
  fresh()
  await openVaultFor(WORDS_A, PUBKEY_A)

  mock.timers.enable({ apis: ['setTimeout', 'Date'], now: BASE_NOW * 1000 })
  try {
    await withFakeRelays(async (net) => {
      assertOk(await api.fetchRecords())
      assertOk(
        await api.publishRecords(
          base64urlnopad.encode(utf8ToBytes('{"contacts":[]}')),
          BASE_NOW,
          JSON.stringify([LIST_RELAYS[0]]),
        ),
      )

      assert.equal(net.receivedEvents.length, 1)
      const { event } = net.receivedEvents[0]
      const expectedListPubkey = listPubkeyOf(SECRET_A)
      assert.notEqual(expectedListPubkey, PUBKEY_A)
      assert.equal(event.pubkey, expectedListPubkey)
      assert.equal(event.kind, LIST_KIND)
      assert.deepEqual(event.tags, [['d', listDOf(SECRET_A)]])
      assert.equal(verifyEvent(event), true)
      assert.equal(listEventIsMine(SECRET_A, event), true)
      assert.equal(JSON.stringify(event).includes(PUBKEY_A), false)
    })
  } finally {
    mock.timers.reset()
  }
})

test('H-2: stale created_at and more-than-one-day future created_at fail stale-record', async () => {
  fresh()
  await openVaultFor(WORDS_A, PUBKEY_A)
  const T = BASE_NOW - 100
  const existing = await makeSealedCopy(SECRET_A, '{"v":1}', T)
  const payload = base64urlnopad.encode(utf8ToBytes('{"v":2}'))
  const targets = JSON.stringify([LIST_RELAYS[0]])

  mock.timers.enable({ apis: ['setTimeout', 'Date'], now: BASE_NOW * 1000 })
  try {
    await withFakeRelays(async (net) => {
      net.seed(LIST_RELAYS[0], existing)
      assertOk(await api.fetchRecords())

      assertFail(await api.publishRecords(payload, T, targets), 'stale-record')
      assertFail(await api.publishRecords(payload, T - 1, targets), 'stale-record')
      assertFail(await api.publishRecords(payload, BASE_NOW + MAX_FUTURE_SECONDS + 1, targets), 'stale-record')

      const okEnv = await api.publishRecords(payload, T + 1, targets)
      assert.deepEqual(JSON.parse(assertOk(okEnv)), [LIST_RELAYS[0]])

      assertFail(await api.publishRecords(payload, T + 1, targets), 'stale-record')

      // Unreadable signed copy still advances the newest created_at floor.
      const corruptNewer = await makeCorruptSignedCopy(SECRET_A, T + 50)
      net.config(LIST_RELAYS[1]).rawEvents = [corruptNewer]
      assertOk(await api.fetchRecords())
      assertFail(await api.publishRecords(payload, T + 50, targets), 'stale-record')
      assertOk(await api.publishRecords(payload, T + 51, targets))
    })
  } finally {
    mock.timers.reset()
  }
})

test('H-3: silent relay times out at 8,000 ms while other relays succeed for fetchRecords and fetchRecordsFor', async () => {
  fresh()
  await openVaultFor(WORDS_A, PUBKEY_A)
  const handle = await deriveHandle(WORDS_A)
  const copy = await makeSealedCopy(SECRET_A, '{"ok":true}', BASE_NOW - 10)
  const silentEvent = await makeSealedCopy(SECRET_A, '{"should":"discard"}', BASE_NOW)
  const expectedB64 = base64urlnopad.encode(paddedBytes('{"ok":true}'))

  mock.timers.enable({ apis: ['setTimeout', 'Date'], now: BASE_NOW * 1000 })
  try {
    await withFakeRelays(async (net) => {
      net.seed(LIST_RELAYS[0], copy)
      net.seed(LIST_RELAYS[1], copy)
      net.seed(LIST_RELAYS[2], copy)
      net.setMode(LIST_RELAYS[3], 'silent-req')
      net.seed(LIST_RELAYS[3], silentEvent)

      const fetchPromise = api.fetchRecords()
      await net.waitForRequests(4)
      mock.timers.tick(8_000)
      const entries = JSON.parse(assertOk(await fetchPromise)) as RelayRecordEntry[]

      assert.equal(entries[0].answered, true)
      assert.equal(entries[0].body, expectedB64)
      assert.equal(entries[1].answered, true)
      assert.equal(entries[2].answered, true)
      assert.deepEqual(entries[3], {
        url: LIST_RELAYS[3],
        answered: false,
        body: null,
        created_at: null,
      })

      net.resetCounts()
      const forPromise = api.fetchRecordsFor(handle)
      await net.waitForRequests(4)
      mock.timers.tick(8_000)
      const bodyResult = JSON.parse(assertOk(await forPromise)) as { body: string | null }
      assert.equal(bodyResult.body, expectedB64)
    })
  } finally {
    mock.timers.reset()
    await api.forgetIdentity(handle)
  }
})

test('H-4: empty EOSE relay is answered:true with null body; errored or CLOSED relay is answered:false', async () => {
  fresh()
  await openVaultFor(WORDS_A, PUBKEY_A)

  mock.timers.enable({ apis: ['setTimeout', 'Date'], now: BASE_NOW * 1000 })
  try {
    await withFakeRelays(async (net) => {
      net.setMode(LIST_RELAYS[0], 'normal')
      net.setMode(LIST_RELAYS[1], 'error')
      net.setMode(LIST_RELAYS[2], 'closed')
      net.setMode(LIST_RELAYS[3], 'close-before-eose')
      net.seed(LIST_RELAYS[3], await makeSealedCopy(SECRET_A, '{"dropped":1}', BASE_NOW))

      const entries = JSON.parse(assertOk(await api.fetchRecords())) as RelayRecordEntry[]
      assert.deepEqual(entries, [
        { url: LIST_RELAYS[0], answered: true, body: null, created_at: null },
        { url: LIST_RELAYS[1], answered: false, body: null, created_at: null },
        { url: LIST_RELAYS[2], answered: false, body: null, created_at: null },
        { url: LIST_RELAYS[3], answered: false, body: null, created_at: null },
      ])
    })
  } finally {
    mock.timers.reset()
  }
})

test('H-5: publishRecords excludes silent and OK-false relays, keeps OK-true relays in LIST_RELAYS order', async () => {
  fresh()
  await openVaultFor(WORDS_A, PUBKEY_A)
  const payload = base64urlnopad.encode(utf8ToBytes('{"contacts":["a"]}'))

  mock.timers.enable({ apis: ['setTimeout', 'Date'], now: BASE_NOW * 1000 })
  try {
    await withFakeRelays(async (net) => {
      assertOk(await api.fetchRecords())

      net.setMode(LIST_RELAYS[0], 'normal')
      net.setMode(LIST_RELAYS[1], 'ok-false')
      net.setMode(LIST_RELAYS[2], 'silent-event')
      net.setMode(LIST_RELAYS[3], 'normal')
      net.resetCounts()

      const reversedTargets = JSON.stringify([LIST_RELAYS[3], LIST_RELAYS[2], LIST_RELAYS[1], LIST_RELAYS[0]])
      const pubPromise = api.publishRecords(payload, BASE_NOW, reversedTargets)
      await net.waitForEvents(4)
      mock.timers.tick(8_000)
      const accepted = JSON.parse(assertOk(await pubPromise)) as string[]
      assert.deepEqual(accepted, [LIST_RELAYS[0], LIST_RELAYS[3]])

      // Publish reaching no relay still returns ok with [] and does not advance newest created_at.
      net.setMode(LIST_RELAYS[0], 'ok-false')
      net.setMode(LIST_RELAYS[3], 'ok-false')
      const noneAccepted = JSON.parse(
        assertOk(await api.publishRecords(payload, BASE_NOW + 1, JSON.stringify([LIST_RELAYS[0], LIST_RELAYS[3]]))),
      ) as string[]
      assert.deepEqual(noneAccepted, [])

      net.setMode(LIST_RELAYS[0], 'normal')
      const retryAccepted = JSON.parse(
        assertOk(await api.publishRecords(payload, BASE_NOW + 1, JSON.stringify([LIST_RELAYS[0]]))),
      ) as string[]
      assert.deepEqual(retryAccepted, [LIST_RELAYS[0]])
    })
  } finally {
    mock.timers.reset()
  }
})

test('fetchRecordsFor with unknown, non-string, or forgotten handle fails bad-input', async () => {
  fresh()
  assertFail(await api.fetchRecordsFor('does-not-exist'), 'bad-input')
  assertFail(await api.fetchRecordsFor(123), 'bad-input')
  assertFail(await api.fetchRecordsFor(null), 'bad-input')

  const handle = await deriveHandle(WORDS_A)
  assertOk(await api.forgetIdentity(handle))
  assertFail(await api.fetchRecordsFor(handle), 'bad-input')
})

test('fetchRecordsFor: network failure, overall 10s timeout, empty result, corrupt copies, ties, future and foreign copies', async () => {
  fresh()
  const handle = await deriveHandle(WORDS_A)

  mock.timers.enable({ apis: ['setTimeout', 'Date'], now: BASE_NOW * 1000 })
  try {
    // All relays error -> network.
    await withFakeRelays(async (net) => {
      for (const url of LIST_RELAYS) net.setMode(url, 'error')
      const env = await api.fetchRecordsFor(handle)
      assertFail(env, 'network')
      assertNoSecretLeak(env, SECRET_A)
    })

    // 10,000 ms overall timeout -> network and all sockets closed.
    useTestRelayTimes({ relayTimeoutMs: 15_000, totalTimeoutMs: 10_000 })
    try {
      await withFakeRelays(async (net) => {
        for (const url of LIST_RELAYS) net.setMode(url, 'silent-req')
        const promise = api.fetchRecordsFor(handle)
        await net.waitForRequests(4)
        mock.timers.tick(10_000)
        assertFail(await promise, 'network')
        assert.equal(net.socketsClosed, 4)
      })
    } finally {
      useTestRelayTimes()
    }

    // At least one relay answers with no signed copy -> {"body":null}.
    await withFakeRelays(async (net) => {
      net.setMode(LIST_RELAYS[1], 'error')
      net.setMode(LIST_RELAYS[2], 'error')
      net.setMode(LIST_RELAYS[3], 'error')
      assert.deepEqual(JSON.parse(assertOk(await api.fetchRecordsFor(handle))), { body: null })
    })

    // Newest signed copy undecryptable -> corrupt even if older readable copy exists.
    await withFakeRelays(async (net) => {
      const olderReadable = await makeSealedCopy(SECRET_A, '{"old":1}', BASE_NOW - 10)
      const newerCorrupt = await makeCorruptSignedCopy(SECRET_A, BASE_NOW)
      net.seed(LIST_RELAYS[0], olderReadable)
      net.seed(LIST_RELAYS[1], newerCorrupt)
      const env = await api.fetchRecordsFor(handle)
      assertFail(env, 'corrupt')
      assertNoSecretLeak(env, SECRET_A)
    })

    // Newest signed copy with plaintext length !== 32,768 -> corrupt.
    await withFakeRelays(async (net) => {
      const tooShort = await makeSealedCopy(SECRET_A, '{"short":true}', BASE_NOW, false)
      net.seed(LIST_RELAYS[0], tooShort)
      assertFail(await api.fetchRecordsFor(handle), 'corrupt')
    })
    await withFakeRelays(async (net) => {
      const tooLong = await makeSealedCopy(SECRET_A, ' '.repeat(RECORD_BYTES + 1), BASE_NOW, false)
      net.seed(LIST_RELAYS[0], tooLong)
      assertFail(await api.fetchRecordsFor(handle), 'corrupt')
    })

    // Tie on created_at picks lexicographically larger body bytes.
    await withFakeRelays(async (net) => {
      const smaller = await makeSealedCopy(SECRET_A, '{"v":"a"}', BASE_NOW)
      const larger = await makeSealedCopy(SECRET_A, '{"v":"z"}', BASE_NOW)
      net.seed(LIST_RELAYS[0], smaller)
      net.seed(LIST_RELAYS[1], larger)
      const res = JSON.parse(assertOk(await api.fetchRecordsFor(handle))) as { body: string }
      assert.deepEqual(base64urlnopad.decode(res.body), paddedBytes('{"v":"z"}'))
    })

    // Copy more than one day in the future is ignored; copy signed by another key is ignored;
    // oversized (>200,000 chars) and malformed frames are ignored.
    await withFakeRelays(async (net) => {
      const valid = await makeSealedCopy(SECRET_A, '{"valid":true}', BASE_NOW - 5)
      const tooFuture = await makeSealedCopy(SECRET_A, '{"future":true}', Math.floor(Date.now() / 1000) + MAX_FUTURE_SECONDS + 1)
      const foreign = await makeForeignSignedCopy(SECRET_A, BASE_NOW + 10)
      const accountSigned = await makeForeignSignedCopy(SECRET_A, BASE_NOW + 20, hexToBytes(SECRET_A))
      net.config(LIST_RELAYS[0]).rawEvents = [valid, tooFuture, foreign, accountSigned]
      net.config(LIST_RELAYS[0]).extraMessages = [
        'not-json{{{',
        JSON.stringify(['EVENT', 'list', { content: 'x'.repeat(200_001) }]),
      ]

      const res = JSON.parse(assertOk(await api.fetchRecordsFor(handle))) as { body: string }
      assert.deepEqual(base64urlnopad.decode(res.body), paddedBytes('{"valid":true}'))
    })
  } finally {
    mock.timers.reset()
    await api.forgetIdentity(handle)
  }
})

test('publishRecords validates payload size, UTF-8, createdAt, session fetch state, and relay targets', async () => {
  fresh()
  await openVaultFor(WORDS_A, PUBKEY_A)
  const validPayload = base64urlnopad.encode(utf8ToBytes('{"ok":1}'))
  const overLimitPayload = base64urlnopad.encode(new Uint8Array(RECORD_BYTES + 1).fill(0x61))
  const invalidUtf8Payload = base64urlnopad.encode(new Uint8Array([0xff, 0xfe]))

  mock.timers.enable({ apis: ['setTimeout', 'Date'], now: BASE_NOW * 1000 })
  try {
    await withFakeRelays(async (net) => {
      // Publish before fetchRecords in this session -> bad-input.
      assertFail(await api.publishRecords(validPayload, BASE_NOW, JSON.stringify([LIST_RELAYS[0]])), 'bad-input')

      // fetchRecordsFor must not populate session publish state.
      const handle = await deriveHandle(WORDS_A)
      assertOk(await api.fetchRecordsFor(handle))
      await api.forgetIdentity(handle)
      assertFail(await api.publishRecords(validPayload, BASE_NOW, JSON.stringify([LIST_RELAYS[0]])), 'bad-input')

      // Relay 3 fails to answer in fetchRecords.
      net.setMode(LIST_RELAYS[3], 'error')
      assertOk(await api.fetchRecords())

      // Payload > 32,768 bytes -> record-too-large.
      assertFail(await api.publishRecords(overLimitPayload, BASE_NOW, JSON.stringify([LIST_RELAYS[0]])), 'record-too-large')

      // Bad payload / createdAt / to inputs -> bad-input.
      assertFail(await api.publishRecords(invalidUtf8Payload, BASE_NOW, JSON.stringify([LIST_RELAYS[0]])), 'bad-input')
      assertFail(await api.publishRecords('not+valid/b64=', BASE_NOW, JSON.stringify([LIST_RELAYS[0]])), 'bad-input')
      assertFail(await api.publishRecords(123, BASE_NOW, JSON.stringify([LIST_RELAYS[0]])), 'bad-input')
      assertFail(await api.publishRecords(validPayload, -1, JSON.stringify([LIST_RELAYS[0]])), 'bad-input')
      assertFail(await api.publishRecords(validPayload, 1.5, JSON.stringify([LIST_RELAYS[0]])), 'bad-input')
      assertFail(await api.publishRecords(validPayload, BASE_NOW, '[]'), 'bad-input')
      assertFail(await api.publishRecords(validPayload, BASE_NOW, JSON.stringify([LIST_RELAYS[3]])), 'bad-input')
      assertFail(await api.publishRecords(validPayload, BASE_NOW, JSON.stringify(['wss://evil.example'])), 'bad-input')
      assertFail(
        await api.publishRecords(validPayload, BASE_NOW, JSON.stringify([LIST_RELAYS[0], LIST_RELAYS[0]])),
        'bad-input',
      )

      // New session resets remembered answered relays.
      fresh()
      await openVaultFor(WORDS_A, PUBKEY_A)
      assertFail(await api.publishRecords(validPayload, BASE_NOW, JSON.stringify([LIST_RELAYS[0]])), 'bad-input')
    })
  } finally {
    mock.timers.reset()
  }
})

test('exportBackupFile, openBackupFile and openBackupFileFor round-trip, authenticate and never leak secrets', async () => {
  fresh()
  await openVaultFor(WORDS_A, PUBKEY_A)
  const payload = base64urlnopad.encode(utf8ToBytes('{"contacts":["abc"]}'))

  const sealed = assertOk(await api.exportBackupFile(payload, BASE_NOW))
  const parsed = JSON.parse(sealed) as { v: number; format: string; event: NostrEvent }
  assert.equal(parsed.v, 1)
  assert.equal(parsed.format, 'ilchon-contact-list-backup')
  assert.equal(parsed.event.kind, LIST_KIND)
  assert.equal(sealed.toLowerCase().includes(SECRET_A), false)
  assert.equal(sealed.includes(PUBKEY_A), false)
  assert.equal(sealed.toLowerCase().includes('ilchon-contact-list-backup'), true)
  assert.equal(JSON.stringify(parsed.event).toLowerCase().includes('ilchon'), false)

  // Same unlocked vault decrypts exact 32 KiB padded payload.
  const openedUnlocked = base64urlnopad.decode(assertOk(await api.openBackupFile(sealed)))
  assert.deepEqual(openedUnlocked, paddedBytes('{"contacts":["abc"]}'))

  // Derived temporary handle (restore flow without vault) decrypts cleanly and wrong words fail corrupt.
  const handleA = await deriveHandle(WORDS_A)
  const handleB = await deriveHandle('abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon about')
  const openedForA = base64urlnopad.decode(assertOk(await api.openBackupFileFor(handleA, sealed)))
  assert.deepEqual(openedForA, paddedBytes('{"contacts":["abc"]}'))
  assertFail(await api.openBackupFileFor(handleB, sealed), 'corrupt')
  await api.forgetIdentity(handleA)
  await api.forgetIdentity(handleB)

  // Tampered wrapper, forged event, bad format, malformed JSON, or oversized text fail corrupt.
  assertFail(await api.openBackupFile('not-json'), 'corrupt')
  assertFail(await api.openBackupFile('x'.repeat(200_001)), 'corrupt')
  assertFail(await api.openBackupFile(JSON.stringify({ ...parsed, format: 'other' })), 'corrupt')
  assertFail(await api.openBackupFile(JSON.stringify({ ...parsed, v: 2 })), 'corrupt')
  const flippedSig = `${parsed.event.sig.slice(0, -1)}${parsed.event.sig.endsWith('0') ? '1' : '0'}`
  assertFail(
    await api.openBackupFile(
      JSON.stringify({ ...parsed, event: { ...parsed.event, sig: flippedSig } }),
    ),
    'corrupt',
  )

  // Bad inputs rejected before encryption.
  assertFail(await api.exportBackupFile(base64urlnopad.encode(new Uint8Array(RECORD_BYTES + 1).fill(0x61)), BASE_NOW), 'record-too-large')
  assertFail(await api.exportBackupFile(payload, -1), 'bad-input')

  // Locked session rejects exportBackupFile and openBackupFile with not-allowed.
  fresh()
  assertFail(await api.exportBackupFile(payload, BASE_NOW), 'not-allowed')
  assertFail(await api.openBackupFile(sealed), 'not-allowed')
})
