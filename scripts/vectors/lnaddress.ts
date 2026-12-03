/**
 * Vectors for src/lib/lnurl: reading a lightning address, and judging the two LNURL-pay answers behind it.
 * Cases come first from scripts/check-lnurl.ts, then boundaries.
 *
 * `judgeLnurl(address, sats, first, second, now)` is `createLnurl().invoice` (or `check` when `sats` is not
 * passed) with the two answers given as body text, `null` meaning the request failed. Its result is the URLs
 * requested, then the invoice or the failure. What depends on the transport itself (HTTP status, redirects,
 * body size, body bytes that are not UTF-8, the time limit) has no case here.
 */
import { sha256 } from '@noble/hashes/sha2.js'
import { utf8ToBytes } from '@noble/hashes/utils.js'
import { bech32 } from '@scure/base'
import { createLnurl, LnurlFailure, MAX_METADATA_BYTES, parseLnAddress } from '../../src/lib/lnurl'
import { buildInvoice, intWords, tagged } from '../invoice-fixture'
import { type CaseSpec, defineFunction, type ExpectedOverride, type VectorFile } from './kit'

const NOW_MS = 1_800_000_000_000
const NOW_S = NOW_MS / 1000
const ADDRESS = 'alice@example.com'
const SATS = 30_000
const CALLBACK = 'https://pay.example.net/cb?k=1'
const METADATA = JSON.stringify([
  ['text/plain', 'Pay alice'],
  ['text/identifier', ADDRESS],
])

const hField = (text: string) => tagged(23, bech32.toWords(sha256(utf8ToBytes(text))))
const invoice = (hrp = 'lnbc300u', fields: number[][] = [hField(METADATA)], createdAt = NOW_S) => buildInvoice(hrp, createdAt, fields)

const payRequest = (change: Record<string, unknown> = {}) => JSON.stringify({ tag: 'payRequest', callback: CALLBACK, minSendable: 1_000, maxSendable: 100_000_000_000, metadata: METADATA, ...change })
const answer = (pr: unknown = invoice()) => JSON.stringify({ pr, routes: [] })

interface Judgement {
  requests: string[]
  invoice?: string
  failure?: { code: string; minSats?: number; maxSats?: number }
}

interface Input {
  address: string
  sats: number | undefined
  first: string | null
  second: string | null
  now: number
}

async function judge({ address, sats, first, second, now }: Input): Promise<Judgement> {
  const requests: string[] = []
  const fakeFetch = (async (url: string | URL) => {
    requests.push(String(url))
    const body = requests.length === 1 ? first : second
    if (body === null) throw new TypeError('request failed')
    return new Response(body)
  }) as typeof fetch
  const lnurl = createLnurl({ fetch: fakeFetch, now: () => now })
  try {
    if (sats === undefined) {
      await lnurl.check(address)
      return { requests }
    }
    return { requests, invoice: await lnurl.invoice(address, sats) }
  } catch (e) {
    if (!(e instanceof LnurlFailure)) throw e
    const failure = { code: e.code, ...(e.minSats !== undefined && { minSats: e.minSats }), ...(e.maxSats !== undefined && { maxSats: e.maxSats }) }
    return { requests, failure }
  }
}

// ---------------------------------------------------------------- parseLnAddress

const OK_ADDRESSES = [ADDRESS, 'a.b+c_d-e@sub.example.co.kr', ' Alice@Example.COM ', 'ａｌｉｃｅ＠ｅｘａｍｐｌｅ．ｃｏｍ', `${'a'.repeat(64)}@example.com`]

/** Domains with an `xn--` label, some of which do not decode: the URL standard takes them all. */
const XN_ADDRESSES = ['x@xn--p1ai.example', 'x@example.xn--p1ai', 'x@xn--a.example', 'x@xn--zz--zz.example', 'x@xn--99999999999.example']

const BAD_ADDRESSES = [
  '@example.com',
  'alice@',
  'alice@localhost',
  'alice@1.2.3.44',
  'alice@example.onion',
  'al ice@example.com',
  `${'a'.repeat(65)}@example.com`,
  'alice@printer.local',
  'alice@svc.internal',
  'alice@box.lan',
  'alice@nas.home.arpa',
  'alice@app.localhost',
  'alicé@example.com',
  'alice@exämple.com',
  'alice@example.c',
  'alice@[127.0.0.1]',
  'alice@example.com/path',
  'alice@@example.com',
  'Not An Address',
  '',
]

/** Hosts the URL parser reads as IP addresses, and user names it would take out of the path. */
const IP_AND_DOT_ADDRESSES = [
  'u@127.0.0.0x1',
  'u@0x7f.0x1',
  'u@10.0.0.0xa',
  'u@192.168.1.0x1',
  'u@0177.0.0.1',
  'u@0177.0.0.0x1',
  'u@0x7f000001.0x',
  'u@2130706433',
  'u@0x7f000001',
  'u@[::1]',
  'u@[fd00::1]',
  'u@[::ffff:127.0.0.1]',
  '.@example.com',
  '..@example.com',
]

/** A domain of `length` characters made of labels of at most 63. */
const domainOfLength = (length: number) => `${'a'.repeat(63)}.${'b'.repeat(63)}.${'c'.repeat(63)}.${'d'.repeat(length - 192)}`

const parseCase = (address: string, label = JSON.stringify(address)): CaseSpec => [`parse: ${label}`, [address]]

const PARSE_CASES: CaseSpec[] = [
  ...[...OK_ADDRESSES, ...XN_ADDRESSES, ...BAD_ADDRESSES, ...IP_AND_DOT_ADDRESSES].map((a) => parseCase(a)),
  parseCase(`u@${domainOfLength(253)}`, 'domain of 253 characters'),
  parseCase(`u@${domainOfLength(254)}`, 'domain of 254 characters'),
]

const PARSE_OVERRIDES: Record<string, ExpectedOverride> = Object.fromEntries(XN_ADDRESSES.map((a) => [`parse: ${JSON.stringify(a)}`, { corrected: 'O-8', expected: a }]))

// ---------------------------------------------------------------- judgeLnurl

const FIRST_URL = 'https://example.com/.well-known/lnurlp/alice'

const cases: Array<[string, Input]> = []
const overrides: Record<string, { corrected: string; refused?: true }> = {}

const base: Input = { address: ADDRESS, sats: SATS, first: payRequest(), second: answer(), now: NOW_MS }

function pay(name: string, change: Partial<Input> = {}): string {
  const full = `invoice: ${name}`
  cases.push([full, { ...base, ...change }])
  return full
}

function look(name: string, change: Partial<Input> = {}): string {
  const full = `check: ${name}`
  cases.push([full, { ...base, sats: undefined, second: null, ...change }])
  return full
}

/** A callback the rules refuse outright, so no second request is made. */
function refusedCallback(name: string, callback: string): void {
  overrides[pay(name, { first: payRequest({ callback }) })] = { corrected: 'O-13', refused: true }
}

// Success.
pay('the invoice for the amount')
pay('upper case invoice', { second: answer(invoice().toUpperCase()) })
pay('invoice without a description hash', { second: answer(invoice('lnbc300u', [])) })
pay('invoice that expires in a day', { second: answer(invoice('lnbc300u', [hField(METADATA), tagged(6, intWords(86_400, 4))])) })
pay('callback without a query', { first: payRequest({ callback: 'https://pay.example.net/cb' }) })
pay('callback on another domain', { first: payRequest({ callback: 'https://other.example.org/lnurl/pay' }) })
pay('address trimmed and lower cased', { address: ' Alice@Example.COM ' })
pay('plus in the user name', { address: 'alice+tips@example.com' })

// The invoice that comes back.
const WRONG_INVOICES: Array<[string, string]> = [
  ['10 pico more than asked', invoice('lnbc300000010p')],
  ['10 pico less than asked', invoice('lnbc299999990p')],
  ['3 milli-bitcoin', invoice('lnbc3m')],
  ['no amount', invoice('lnbc')],
  ['testnet', invoice('lntb300u')],
  ['signet', invoice('lntbs300u')],
  ['regtest', invoice('lnbcrt300u')],
  ['expired', invoice('lnbc300u', [hField(METADATA)], NOW_S - 4_000)],
  ['100 seconds left', invoice('lnbc300u', [hField(METADATA)], NOW_S - 3_500)],
  ['exactly 120 seconds left', invoice('lnbc300u', [hField(METADATA)], NOW_S - 3_480)],
  ['hash of another description', invoice('lnbc300u', [hField('[["text/plain","Pay mallory"]]')])],
  ['hash of the metadata with one byte more', invoice('lnbc300u', [hField(`${METADATA} `)])],
  ['not an invoice', 'hello'],
  ['longer than 4096 characters', `lnbc${'q'.repeat(4_093)}`],
]
for (const [name, pr] of WRONG_INVOICES) pay(name, { second: answer(pr) })
pay('121 seconds left', { second: answer(invoice('lnbc300u', [hField(METADATA)], NOW_S - 3_479)) })

// The first answer.
const BAD_FIRST: Array<[string, string]> = [
  ['not JSON', 'not json'],
  ['an array', '[]'],
  ['null', 'null'],
  ['status ERROR', JSON.stringify({ status: 'ERROR', reason: 'no such user' })],
  ['status error in lower case', payRequest({ status: 'error' })],
  ['another tag', payRequest({ tag: 'withdrawRequest' })],
  ['http callback', payRequest({ callback: 'http://pay.example.net/cb' })],
  ['no callback', payRequest({ callback: undefined })],
  ['callback that is not a URL', payRequest({ callback: 'not a url' })],
  ['minimum over maximum', payRequest({ minSendable: 2_000, maxSendable: 1_000 })],
  ['minimum 0', payRequest({ minSendable: 0 })],
  ['minimum as text', payRequest({ minSendable: '1000' })],
  ['maximum 2^60', payRequest({ maxSendable: 2 ** 60 })],
  ['no metadata', payRequest({ metadata: undefined })],
  ['metadata that is not text', payRequest({ metadata: [['text/plain', 'x']] })],
  ['metadata one byte over 8 KiB', payRequest({ metadata: 'a'.repeat(MAX_METADATA_BYTES + 1) })],
  ['metadata over 8 KiB in bytes, not in characters', payRequest({ metadata: '가'.repeat(2_800) })],
]
for (const [name, first] of BAD_FIRST) pay(`first answer ${name}`, { first })
const FULL_METADATA = 'a'.repeat(MAX_METADATA_BYTES)
pay('metadata of exactly 8 KiB', { first: payRequest({ metadata: FULL_METADATA }), second: answer(invoice('lnbc300u', [hField(FULL_METADATA)])) })

// The second answer.
pay('second answer status ERROR', { second: JSON.stringify({ status: 'ERROR', reason: 'try later' }) })
pay('second answer without an invoice', { second: JSON.stringify({ routes: [] }) })
pay('second answer with a number as the invoice', { second: answer(42) })
pay('second answer not JSON', { second: 'not json' })

// Requests that fail.
pay('first request fails', { first: null })
pay('second request fails', { second: null })
overrides[pay('domain whose punycode does not decode, first request fails', { address: 'alice@xn--a.example', first: null })] = { corrected: 'O-8' }

// Amount range.
const RANGE = payRequest({ minSendable: 1_000_000, maxSendable: 50_000_000 })
pay('500 sats under the minimum', { sats: 500, first: RANGE })
pay('60000 sats over the maximum', { sats: 60_000, first: RANGE })
pay('range bounds rounded inwards to whole sats', { sats: 1, first: payRequest({ minSendable: 1_000_500, maxSendable: 50_000_999 }) })
pay('exactly the minimum', { sats: 1_000, first: RANGE, second: answer(invoice('lnbc10u')) })
pay('exactly the maximum', { sats: 50_000, first: RANGE, second: answer(invoice('lnbc500u')) })
pay('0 sats', { sats: 0 })
pay('-5 sats', { sats: -5 })
const OUT_OF_DOMAIN = new Set([pay('1.5 sats', { sats: 1.5 }), pay('NaN sats', { sats: Number.NaN })])

// Addresses refused before any request.
for (const address of ['alice@localhost', 'Not An Address', ...IP_AND_DOT_ADDRESSES]) pay(`to ${JSON.stringify(address)}`, { address })

// Callback hosts and schemes that never get the second request.
for (const callback of [
  'https://localhost/cb',
  'https://localhost:8080/cb',
  'https://router/cb',
  'https://router.local/cb',
  'https://nas.home.arpa/cb',
  'https://svc.internal/cb',
  'https://box.lan/cb',
  'https://app.localhost/cb',
  'https://abcdefghijklmnop.onion/cb',
  'https://user:pw@pay.example.net/cb',
  'ftp://pay.example.net/cb',
  'javascript:alert(1)',
])
  pay(`callback ${callback}`, { first: payRequest({ callback }) })

// Callback text the rules refuse as written.
for (const callback of [
  'https://1.2.3.4/cb',
  'https://127.0.0.1/cb',
  'https://10.0.0.1/cb',
  'https://192.168.0.1/cb',
  'https://169.254.169.254/latest',
  'https://[::1]/cb',
  'https://[fd00::1]/cb',
  'https://0x7f.1/cb',
  'https://2130706433/cb',
  'https://pay.example.net./cb',
  'https://localhost./cb',
  'https://localhost../cb',
  'https://printer.local./cb',
  'https://x.onion./cb',
  'https://svc.internal./cb',
  'https://router./cb',
  'https://PAY.example.net/cb',
  'https://pay_x.example.net/cb',
  'https://pay!x.example.net/cb',
  'HTTPS://pay.example.net/cb',
  'https://pay.example.net',
  'https://pay.example.net?k=1',
  'https://pay.example.net/cb?k=a+b',
  'https://pay.example.net/cb?k=a=b',
  'https://pay.example.net/cb?k',
  'https://pay.example.net/cb?a=1&&b=2',
])
  refusedCallback(`callback ${callback}`, callback)

// An amount already in the callback query is replaced, and the other parameters keep their place.
pay('callback query with an amount only', { first: payRequest({ callback: 'https://pay.example.net/cb?amount=1' }) })
for (const query of ['amount=1&k=v', 'k=v&amount=1&amount=2'])
  overrides[pay(`callback query ${query}`, { first: payRequest({ callback: `https://pay.example.net/cb?${query}` }) })] = { corrected: 'O-13' }

// A lone surrogate has no UTF-8 form: the hash is over the bytes with U+FFFD in its place.
const SURROGATE_METADATA = '[["text/plain","\ud800"]]'
pay('metadata with a lone surrogate', {
  first: payRequest({ metadata: SURROGATE_METADATA }),
  second: answer(invoice('lnbc300u', [hField(SURROGATE_METADATA.replace('\ud800', '�'))])),
})

// check: the first answer only.
look('a payable address')
look('address trimmed and lower cased', { address: ' Alice@Example.COM ' })
look('plus in the user name', { address: 'alice+tips@example.com' })
look('a narrow amount range', { first: RANGE })
look('first answer status ERROR', { first: JSON.stringify({ status: 'ERROR', reason: 'no such user' }) })
look('first answer another tag', { first: payRequest({ tag: 'withdrawRequest' }) })
look('first answer http callback', { first: payRequest({ callback: 'http://pay.example.net/cb' }) })
look('first request fails', { first: null })
look('not an address', { address: 'Not An Address' })
look('IP spelled as a domain', { address: 'u@0x7f.0x1' })
overrides[look('callback with a plus in the query', { first: payRequest({ callback: 'https://pay.example.net/cb?k=a+b' }) })] = { corrected: 'O-13', refused: true }
overrides[look('domain whose punycode does not decode, first request fails', { address: 'alice@xn--a.example', first: null })] = { corrected: 'O-8' }

const results = new Map<string, Judgement>()
for (const [name, input] of cases) results.set(name, await judge(input))

const nameOf = new Map(cases.map(([name, input]) => [JSON.stringify([input.address, String(input.sats), input.first, input.second, input.now]), name]))
if (nameOf.size !== cases.length) throw new Error('two judgeLnurl cases have the same input')

function judgeLnurl(address: string, sats: number | undefined, first: string | null, second: string | null, now: number): Judgement {
  return results.get(nameOf.get(JSON.stringify([address, String(sats), first, second, now]))!)!
}

/** What a case marked as corrected must give: refused after the first request, or what the code gives. */
const judgeOverrides: Record<string, ExpectedOverride> = Object.fromEntries(
  Object.entries(overrides).map(([name, { corrected, refused }]) => [name, { corrected, expected: refused ? { requests: [FIRST_URL], failure: { code: 'refused' } } : results.get(name)! }]),
)

export function vectorFile(): VectorFile {
  return {
    module: 'lnaddress',
    constants: { MAX_METADATA_BYTES },
    functions: {
      parseLnAddress: defineFunction(['address'], parseLnAddress, PARSE_CASES, { expectedOverride: PARSE_OVERRIDES }),
      judgeLnurl: defineFunction(
        ['address', 'sats', 'first', 'second', 'now'],
        judgeLnurl,
        cases.map(([name, i]): CaseSpec => {
          const args = [i.address, i.sats, i.first, i.second, i.now]
          return OUT_OF_DOMAIN.has(name) ? [name, args, { outOfDomain: true }] : [name, args]
        }),
        { expectedOverride: judgeOverrides },
      ),
    },
  }
}
