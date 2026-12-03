/**
 * Vectors for src/lib/rates: the price read from one exchange's response body, or null when it gives none.
 * The reading is not exported by src/, so each body is served by a stand-in fetch to a fresh rates source
 * while every other address fails. All answers are collected before the cases are built.
 */
import { createRatesSource } from '../../src/lib/rates'
import { type CaseSpec, defineFunction, type ExpectedOverride, type VectorFile } from './kit'

const SOURCES = {
  upbit: { url: 'https://api.upbit.com/v1/ticker?markets=KRW-BTC', currency: 'KRW' },
  bithumb: { url: 'https://api.bithumb.com/public/ticker/BTC_KRW', currency: 'KRW' },
  coinbase: { url: 'https://api.coinbase.com/v2/prices/BTC-USD/spot', currency: 'USD' },
  kraken: { url: 'https://api.kraken.com/0/public/Ticker?pair=XBTUSD', currency: 'USD' },
} as const

type Source = keyof typeof SOURCES

const SOURCE_NAMES = Object.keys(SOURCES) as Source[]

/** Each source's response with `price`, given as JSON text, where the price belongs. */
const WITH_PRICE: Record<Source, (price: string) => string> = {
  upbit: (p) => `[{"market":"KRW-BTC","trade_price":${p}}]`,
  bithumb: (p) => `{"status":"0000","data":{"closing_price":${p}}}`,
  coinbase: (p) => `{"data":{"base":"BTC","currency":"USD","amount":${p}}}`,
  kraken: (p) => `{"error":[],"result":{"XXBTZUSD":{"c":[${p},"0.10000000"]}}}`,
}

const PRICES: Array<[name: string, json: string]> = [
  ['number price', '95000000'],
  ['number price with decimals', '65000.25'],
  ['text price', '"95000000"'],
  ['text price with decimals', '"65000.25000"'],
  ['zero', '0'],
  ['text zero', '"0"'],
  ['negative number', '-1'],
  ['negative text', '"-65000"'],
  ['empty text', '""'],
  ['text that is not a number', '"abc"'],
  ['text with a thousands separator', '"65,000"'],
  ['number too large to hold', '1e999'],
  ['text Infinity', '"Infinity"'],
  ['text NaN', '"NaN"'],
  ['null price', 'null'],
  ['true as price', 'true'],
  ['object as price', '{}'],
]

/** Price texts that must give no price although JavaScript's Number() reads them. */
const REFUSED_TEXTS: Array<[name: string, text: string]> = [
  ['hexadecimal text 0x10', '0x10'],
  ['exponent text 1e3', '1e3'],
  ['text 12 with spaces around it', ' 12 '],
]

const BODIES: Array<[name: string, body: string]> = [
  ['empty body', ''],
  ['body that is not JSON', '<html>busy</html>'],
  ['JSON cut short', '{"data":'],
  ['JSON null', 'null'],
  ['empty object', '{}'],
  ['empty array', '[]'],
]

const MISSING: Record<Source, Array<[name: string, body: string]>> = {
  upbit: [
    ['no price field', '[{"market":"KRW-BTC"}]'],
    ['ticker not in an array', '{"trade_price":95000000}'],
    ['only the first ticker counts', '[{},{"trade_price":95000000}]'],
  ],
  bithumb: [
    ['no price field', '{"status":"0000","data":{}}'],
    ['no data', '{"status":"5600"}'],
    ['null data', '{"data":null}'],
  ],
  coinbase: [
    ['no price field', '{"data":{"base":"BTC"}}'],
    ['no data', '{"errors":[{"id":"not_found"}]}'],
    ['null data', '{"data":null}'],
  ],
  kraken: [
    ['no last trade', '{"result":{"XXBTZUSD":{}}}'],
    ['empty last trade', '{"result":{"XXBTZUSD":{"c":[]}}}'],
    ['no result', '{"error":["EQuery:Unknown asset pair"]}'],
    ['empty result', '{"error":[],"result":{}}'],
    ['pair under another name', '{"result":{"XBTUSD":{"c":["65000.1","1"]}}}'],
    ['only the first pair counts', '{"result":{"AAA":{"c":["1.5","1"]},"BBB":{"c":["2.5","1"]}}}'],
    ['first pair without a price', '{"result":{"AAA":{},"BBB":{"c":["2.5","1"]}}}'],
  ],
}

const specs: CaseSpec[] = []
const overrides: Record<string, ExpectedOverride> = {}
for (const source of SOURCE_NAMES) {
  const add = (name: string, body: string) => specs.push([`parse: ${source} ${name}`, [source, body]])
  for (const [name, price] of PRICES) add(name, WITH_PRICE[source](price))
  for (const [name, text] of REFUSED_TEXTS) {
    add(name, WITH_PRICE[source](JSON.stringify(text)))
    overrides[`parse: ${source} ${name}`] = { corrected: 'O-1', expected: null }
  }
  for (const [name, body] of [...BODIES, ...MISSING[source]]) add(name, body)
}

async function readThroughRatesSource(source: Source, body: string): Promise<number | null> {
  const { url, currency } = SOURCES[source]
  const realFetch = globalThis.fetch
  globalThis.fetch = async (input) =>
    String(input) === url ? new Response(body, { status: 200 }) : new Response('', { status: 503 })
  try {
    return (await createRatesSource().fetch())[currency] ?? null
  } finally {
    globalThis.fetch = realFetch
  }
}

const key = (source: Source, body: string) => JSON.stringify([source, body])

// One at a time: every reading swaps the global fetch.
const results = new Map<string, number | null>()
for (const [, args] of specs) {
  const [source, body] = args as [Source, string]
  results.set(key(source, body), await readThroughRatesSource(source, body))
}

function parseRate(source: Source, body: string): number | null {
  const result = results.get(key(source, body))
  if (result === undefined) throw new Error(`no answer collected for ${source}: ${body}`)
  return result
}

export function vectorFile(): VectorFile {
  return {
    module: 'rates',
    constants: {},
    functions: {
      parseRate: defineFunction(['source', 'body'], parseRate, specs, { expectedOverride: overrides }),
    },
  }
}
