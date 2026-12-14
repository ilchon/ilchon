import { base64urlnopad } from '@scure/base'
import { utf8ToBytes } from '@noble/hashes/utils.js'
import type { NostrEvent } from 'applesauce-core/helpers/event'
import { Relay } from 'applesauce-relay'
import { filter as only, Subscription, tap, type Observable } from 'rxjs'
import { listEventIsMine, listFilter, openList, sealList } from './list_crypto'

export const LIST_RELAYS = [
  'wss://relay.coinos.io',
  'wss://relay.primal.net',
  'wss://purplerelay.com',
  'wss://relay.nostr.net',
] as const

export type ListRelayUrl = (typeof LIST_RELAYS)[number]

export const RECORD_BYTES = 32_768
export const MAX_FUTURE_SECONDS = 86_400

const LIST_RELAY_SET: ReadonlySet<string> = new Set(LIST_RELAYS)
const MAX_MESSAGE_CHARS = 200_000
const DEFAULT_RELAY_TIMEOUT_MS = 8_000
const DEFAULT_TOTAL_TIMEOUT_MS = 10_000
const FETCH_SUB_ID = 'list'

// ignoreBOM keeps decoded UTF-8 byte length identical to the original buffer length.
const utf8Decoder = new TextDecoder('utf-8', { fatal: true, ignoreBOM: true })

let relayTimeoutMs = DEFAULT_RELAY_TIMEOUT_MS
let totalTimeoutMs = DEFAULT_TOTAL_TIMEOUT_MS

export type RecordErrorCode = 'bad-input' | 'network' | 'corrupt' | 'record-too-large'

export class RecordError extends Error {
  constructor(readonly code: RecordErrorCode) {
    super(code)
  }
}

export type RelayRecordEntry = {
  url: ListRelayUrl
  answered: boolean
  body: string | null
  created_at: number | null
}

export type FetchRelayRecordsResult = {
  entries: RelayRecordEntry[]
  answered: Set<ListRelayUrl>
  newestCreatedAt: number | null
}

export function useTestRelayTimes(times?: { relayTimeoutMs?: number; totalTimeoutMs?: number }): void {
  relayTimeoutMs = times?.relayTimeoutMs ?? DEFAULT_RELAY_TIMEOUT_MS
  totalTimeoutMs = times?.totalTimeoutMs ?? DEFAULT_TOTAL_TIMEOUT_MS
}

function nowSeconds(): number {
  return Math.floor(Date.now() / 1000)
}

function compareBytes(a: Uint8Array, b: Uint8Array): number {
  const len = Math.min(a.length, b.length)
  for (let i = 0; i < len; i++) {
    if (a[i] !== b[i]) return a[i] - b[i]
  }
  return a.length - b.length
}

function isSignedCopy(secretKeyHex: string, raw: unknown, maxCreatedAt: number): raw is NostrEvent {
  if (!listEventIsMine(secretKeyHex, raw)) return false
  return Number.isSafeInteger(raw.created_at) && raw.created_at <= maxCreatedAt
}

async function readCopyBody(secretKeyHex: string, event: NostrEvent): Promise<Uint8Array | null> {
  const plaintext = await openList(secretKeyHex, event)
  if (plaintext === null) return null
  const bytes = utf8ToBytes(plaintext)
  return bytes.length === RECORD_BYTES ? bytes : null
}

// RxJS treats invalid JSON as a socket failure. Keep malformed or oversized frames
// out of the relay client so one bad frame cannot hide a later valid backup.
class RecordSocket {
  private readonly socket: WebSocket

  constructor(url: string, protocols?: string | string[]) {
    this.socket = new WebSocket(url, protocols)
  }

  get readyState() { return this.socket.readyState }
  set onopen(handler: WebSocket['onopen']) { this.socket.onopen = handler }
  set onclose(handler: WebSocket['onclose']) { this.socket.onclose = handler }
  set onerror(handler: WebSocket['onerror']) { this.socket.onerror = handler }

  set onmessage(handler: WebSocket['onmessage']) {
    this.socket.onmessage = handler && ((event) => {
      if (typeof event.data !== 'string' || event.data.length > MAX_MESSAGE_CHARS) return
      let frame: unknown
      try {
        frame = JSON.parse(event.data)
      } catch {
        return
      }
      if (!Array.isArray(frame) || typeof frame[1] !== 'string') return
      if (frame[0] === 'EVENT' && (frame[2] === null || typeof frame[2] !== 'object')) return
      if (frame[0] === 'OK' && typeof frame[2] !== 'boolean') return
      if (frame[0] === 'CLOSED' && frame[2] != null && typeof frame[2] !== 'string') return
      handler.call(this.socket, event)
    })
  }

  send(text: string) { this.socket.send(text) }
  close(...args: Parameters<WebSocket['close']>) { this.socket.close(...args) }
}

function relayRequest<T>(
  url: ListRelayUrl,
  request: (relay: Relay) => Observable<T>,
  signal?: AbortSignal,
): Promise<T | undefined> {
  return new Promise((resolve) => {
    if (signal?.aborted) {
      resolve(undefined)
      return
    }
    const relay = new Relay(url, {
      WebSocket: RecordSocket as unknown as typeof WebSocket,
      keepAlive: 0,
      eventTimeout: relayTimeoutMs,
    })
    const subscription = new Subscription()
    const finish = (result?: T) => {
      if (subscription.closed) return
      clearTimeout(timer)
      signal?.removeEventListener('abort', onAbort)
      subscription.unsubscribe()
      relay.close()
      resolve(result)
    }
    const onAbort = () => finish()
    const timer = setTimeout(onAbort, relayTimeoutMs)
    signal?.addEventListener('abort', onAbort, { once: true })
    subscription.add(relay.error$.pipe(only((error) => error !== null)).subscribe(onAbort))
    subscription.add(relay.close$.subscribe(onAbort))
    subscription.add(request(relay).subscribe({
      next: (value) => finish(value),
      error: onAbort,
      complete: onAbort,
    }))
  })
}

async function queryRelay(
  url: ListRelayUrl,
  filter: ReturnType<typeof listFilter>,
  signal?: AbortSignal,
): Promise<{ answered: boolean; rawEvents: unknown[] }> {
  const rawEvents: unknown[] = []
  const reply = await relayRequest(
    url,
    (relay) => relay.req(filter, { id: FETCH_SUB_ID }).pipe(
      tap((message) => {
        if (message.type === 'EVENT') rawEvents.push(message.event)
      }),
      only((message) => message.type === 'EOSE' || message.type === 'CLOSED'),
    ),
    signal,
  )
  return reply?.type === 'EOSE' ? { answered: true, rawEvents } : { answered: false, rawEvents: [] }
}

async function publishToRelay(url: ListRelayUrl, event: NostrEvent): Promise<boolean> {
  return (await relayRequest(url, (relay) => relay.event(event)))?.ok === true
}

export function prepareRecordPayload(rawBytes: Uint8Array): string {
  if (rawBytes.length > RECORD_BYTES) throw new RecordError('record-too-large')
  // Trailing ASCII spaces keep JSON plaintexts valid while fixing ciphertext size.
  const padded = new Uint8Array(RECORD_BYTES)
  padded.fill(0x20)
  padded.set(rawBytes)
  try {
    return utf8Decoder.decode(padded)
  } catch {
    throw new RecordError('bad-input')
  }
}

export function parsePublishTargets(raw: unknown): ListRelayUrl[] {
  if (!Array.isArray(raw) || raw.length === 0) throw new RecordError('bad-input')
  const seen = new Set<ListRelayUrl>()
  const targets: ListRelayUrl[] = []
  for (const item of raw) {
    if (typeof item !== 'string' || !LIST_RELAY_SET.has(item)) throw new RecordError('bad-input')
    const url = item as ListRelayUrl
    if (seen.has(url)) throw new RecordError('bad-input')
    seen.add(url)
    targets.push(url)
  }
  return targets
}

export async function fetchRelayRecords(secretKeyHex: string): Promise<FetchRelayRecordsResult> {
  const maxCreatedAt = nowSeconds() + MAX_FUTURE_SECONDS
  const filter = listFilter(secretKeyHex)
  const responses = await Promise.all(LIST_RELAYS.map((url) => queryRelay(url, filter)))
  const answered = new Set<ListRelayUrl>()
  let newestCreatedAt: number | null = null
  const entries: RelayRecordEntry[] = []

  for (let i = 0; i < LIST_RELAYS.length; i++) {
    const url = LIST_RELAYS[i]
    const response = responses[i]
    if (!response.answered) {
      entries.push({ url, answered: false, body: null, created_at: null })
      continue
    }
    answered.add(url)
    let best: { bytes: Uint8Array; created_at: number } | null = null
    for (const raw of response.rawEvents) {
      if (!isSignedCopy(secretKeyHex, raw, maxCreatedAt)) continue
      if (newestCreatedAt === null || raw.created_at > newestCreatedAt) {
        newestCreatedAt = raw.created_at
      }
      const bytes = await readCopyBody(secretKeyHex, raw)
      if (!bytes) continue
      if (
        !best ||
        raw.created_at > best.created_at ||
        (raw.created_at === best.created_at && compareBytes(bytes, best.bytes) > 0)
      ) {
        best = { bytes, created_at: raw.created_at }
      }
    }
    entries.push({
      url,
      answered: true,
      body: best ? base64urlnopad.encode(best.bytes) : null,
      created_at: best ? best.created_at : null,
    })
  }

  return { entries, answered, newestCreatedAt }
}

export async function fetchRecordBody(secretKeyHex: string): Promise<string | null> {
  const maxCreatedAt = nowSeconds() + MAX_FUTURE_SECONDS
  const filter = listFilter(secretKeyHex)
  const TIMED_OUT = Symbol('timeout')
  const controller = new AbortController()
  let overallTimer: ReturnType<typeof setTimeout> | undefined

  const workPromise = (async (): Promise<string | null> => {
    const responses = await Promise.all(
      LIST_RELAYS.map((url) => queryRelay(url, filter, controller.signal)),
    )
    if (controller.signal.aborted) throw new RecordError('network')

    let anyAnswered = false
    const signedCopies: NostrEvent[] = []
    for (const response of responses) {
      if (!response.answered) continue
      anyAnswered = true
      for (const raw of response.rawEvents) {
        if (isSignedCopy(secretKeyHex, raw, maxCreatedAt)) {
          signedCopies.push(raw)
        }
      }
    }

    if (!anyAnswered) throw new RecordError('network')
    if (signedCopies.length === 0) return null

    let newestCreatedAt = signedCopies[0].created_at
    for (let i = 1; i < signedCopies.length; i++) {
      if (signedCopies[i].created_at > newestCreatedAt) {
        newestCreatedAt = signedCopies[i].created_at
      }
    }

    let best: Uint8Array | null = null
    for (const copy of signedCopies) {
      if (copy.created_at !== newestCreatedAt) continue
      const bytes = await readCopyBody(secretKeyHex, copy)
      if (!bytes) continue
      if (!best || compareBytes(bytes, best) > 0) best = bytes
    }

    if (!best) throw new RecordError('corrupt')
    return base64urlnopad.encode(best)
  })()

  workPromise.catch(() => {})

  try {
    const result = await Promise.race([
      workPromise,
      new Promise<typeof TIMED_OUT>((resolve) => {
        overallTimer = setTimeout(() => {
          controller.abort()
          resolve(TIMED_OUT)
        }, totalTimeoutMs)
      }),
    ])
    if (result === TIMED_OUT) throw new RecordError('network')
    return result
  } finally {
    if (overallTimer !== undefined) clearTimeout(overallTimer)
  }
}

export async function publishRelayRecords(
  secretKeyHex: string,
  plaintext: string,
  createdAt: number,
  targets: readonly ListRelayUrl[],
): Promise<ListRelayUrl[]> {
  const event = await sealList(secretKeyHex, plaintext, createdAt)
  const outcomes = await Promise.all(targets.map((url) => publishToRelay(url, event)))
  const accepted = new Set<ListRelayUrl>()
  for (let i = 0; i < targets.length; i++) {
    if (outcomes[i]) accepted.add(targets[i])
  }
  return LIST_RELAYS.filter((url) => accepted.has(url))
}

export const BACKUP_FILE_FORMAT = 'ilchon-contact-list-backup'
export const BACKUP_FILE_VERSION = 1

/** Encrypts and wraps a 32 KiB contact-list payload as an authenticated JSON backup file. */
export async function sealBackupFile(secretKeyHex: string, rawBytes: Uint8Array, createdAt: number): Promise<string> {
  const plaintext = prepareRecordPayload(rawBytes)
  const event = await sealList(secretKeyHex, plaintext, createdAt)
  return JSON.stringify({
    v: BACKUP_FILE_VERSION,
    format: BACKUP_FILE_FORMAT,
    event,
  })
}

/** Verifies and decrypts an authenticated contact-list backup file back into its 32 KiB payload. */
export async function openBackupFile(secretKeyHex: string, fileText: string): Promise<Uint8Array> {
  if (typeof fileText !== 'string' || fileText.length === 0 || fileText.length > MAX_MESSAGE_CHARS) {
    throw new RecordError('corrupt')
  }
  let parsed: unknown
  try {
    parsed = JSON.parse(fileText)
  } catch {
    throw new RecordError('corrupt')
  }
  if (typeof parsed !== 'object' || parsed === null || Array.isArray(parsed)) {
    throw new RecordError('corrupt')
  }
  const envelope = parsed as Record<string, unknown>
  if (
    envelope.v !== BACKUP_FILE_VERSION ||
    envelope.format !== BACKUP_FILE_FORMAT ||
    typeof envelope.event !== 'object' ||
    envelope.event === null ||
    Array.isArray(envelope.event)
  ) {
    throw new RecordError('corrupt')
  }
  const plaintext = await openList(secretKeyHex, envelope.event as NostrEvent)
  if (plaintext === null) throw new RecordError('corrupt')
  const bytes = utf8ToBytes(plaintext)
  if (bytes.length !== RECORD_BYTES) throw new RecordError('corrupt')
  return bytes
}
