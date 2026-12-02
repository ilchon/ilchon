/**
 * Vectors for the text rules shared by every part of the app: how a number and a string are written into
 * JSON, how a string becomes UTF-8 bytes, and how a string is cut to a number of UTF-16 units.
 * The originals are built into JavaScript: String(n), JSON.stringify(s), TextEncoder and slice.
 */
import { type CaseSpec, defineFunction, type VectorFile } from './kit'

const OUT = { outOfDomain: true } as const

const NUMBERS: CaseSpec[] = [
  ['int: zero', [0]],
  ['int: one', [1]],
  ['int: negative', [-42]],
  ['int: trailing zeros', [1000000]],
  ['int: largest safe integer', [Number.MAX_SAFE_INTEGER]],
  ['int: smallest safe integer', [Number.MIN_SAFE_INTEGER]],
  ['int: 2^53', [2 ** 53]],
  ['frac: one half', [0.5]],
  ['frac: negative with integer part', [-1.25]],
  ['frac: one tenth', [0.1]],
  ['frac: sum of one tenth and two tenths', [0.1 + 0.2]],
  ['frac: one third', [1 / 3]],
  ['frac: large integer part', [123456789.125]],
  ['frac: one millionth', [0.000001]],
  ['neg-zero: negative zero', [-0]],
  ['neg-zero: positive zero', [0]],
  ['1e21: 1e20', [1e20]],
  ['1e21: largest number below 1e21', [999999999999999900000]],
  ['1e21: exactly 1e21', [1e21]],
  ['1e21: smallest number above 1e21', [1.0000000000000001e21]],
  ['1e21: negative 1e21', [-1e21]],
  ['1e21: several digits above', [1.2345e22]],
  ['1e21: largest finite number', [Number.MAX_VALUE]],
  ['1e-7: exactly 1e-6', [1e-6]],
  ['1e-7: largest number below 1e-6', [9.999999999999997e-7]],
  ['1e-7: exactly 1e-7', [1e-7]],
  ['1e-7: negative 1e-7', [-1e-7]],
  ['1e-7: several digits below', [1.2345e-7]],
  ['1e-7: smallest positive number', [Number.MIN_VALUE]],
  ['non-finite: NaN', [Number.NaN], OUT],
  ['non-finite: Infinity', [Number.POSITIVE_INFINITY], OUT],
  ['non-finite: negative Infinity', [Number.NEGATIVE_INFINITY], OUT],
]

/** Strings both the JSON writer and the UTF-8 encoder are asked about. */
const STRINGS: CaseSpec[] = [
  ['text: empty', ['']],
  ['text: ASCII', ['hello']],
  ['text: quote and backslash', ['a"b\\c']],
  ['text: slash', ['a/b']],
  ['text: Hangul', ['일촌']],
  ['text: two-byte character', ['é']],
  ['text: line and paragraph separators', ['a b c']],
  ['text: byte order mark', ['﻿a']],
  ['control: NUL', ['a\u0000b']],
  ['control: backspace, tab, line feed, form feed, carriage return', ['\b\t\n\f\r']],
  ['control: vertical tab', ['\u000b']],
  ['control: first block', ['\u0001\u0002\u0003\u0004\u0005\u0006\u0007']],
  ['control: last block', ['\u000e\u000f\u0010\u001a\u001b\u001f']],
  ['control: DEL', ['\u007f']],
  ['control: C1 characters', ['\u0080\u0085\u009f']],
  ['surrogate: pair', ['😀']],
  ['surrogate: pair between letters', ['a😀b']],
  ['surrogate: lone high', ['\ud800']],
  ['surrogate: lone high before a letter', ['\ud800a']],
  ['surrogate: lone high at the end', ['a\udbff']],
  ['surrogate: lone low', ['\udc00']],
  ['surrogate: lone low between letters', ['a\udfffb']],
  ['surrogate: reversed pair', ['\ude00\ud83d']],
  ['surrogate: two highs and a low', ['\ud83d😀']],
]

const CUTS: CaseSpec[] = [
  ['cut: empty text', ['', 3]],
  ['cut: max zero', ['abc', 0]],
  ['cut: shorter than the text', ['abcdef', 3]],
  ['cut: max equal to the length', ['abc', 3]],
  ['cut: max past the length', ['abc', 10]],
  ['cut: Hangul', ['일촌관계', 2]],
  ['cut: lone high at the end with max equal to the length', ['a\ud800', 2]],
  ['cut: lone high at the end with max past the length', ['a\ud800', 10]],
  ['cut: negative max', ['abc', -1], OUT],
  ['cut: negative max past the length', ['abc', -10], OUT],
  ['surrogate: cut before a pair', ['a😀b', 1]],
  ['surrogate: cut inside a pair', ['a😀b', 2]],
  ['surrogate: cut after a pair', ['a😀b', 3]],
  ['surrogate: cut inside a leading pair', ['😀', 1]],
  ['surrogate: cut inside the second pair', ['😀😀', 3]],
  ['surrogate: pair kept whole with max past the length', ['😀', 5]],
  ['surrogate: cut at a lone high before a letter', ['a\ud800b', 2]],
  ['surrogate: cut at two highs', ['\ud800\ud800a', 2]],
  ['surrogate: cut after a lone low', ['a\udc00b', 2]],
]

/** Where the text rule differs from slice: a high surrogate left at the end is dropped too. */
const WHOLE_PAIRS: Record<string, string> = {
  'surrogate: cut inside a pair': 'a',
  'surrogate: cut inside a leading pair': '',
  'surrogate: cut inside the second pair': '😀',
  'surrogate: cut at a lone high before a letter': 'a',
  'surrogate: cut at two highs': '\ud800',
  'cut: lone high at the end with max equal to the length': 'a',
  'cut: lone high at the end with max past the length': 'a',
}

const hex = (bytes: Uint8Array) => Array.from(bytes, (b) => b.toString(16).padStart(2, '0')).join('')

export function vectorFile(): VectorFile {
  return {
    module: 'shared',
    constants: {},
    functions: {
      jsNumberText: defineFunction(['n'], (n: number) => String(n), NUMBERS),
      jsJsonString: defineFunction(['s'], (s: string) => JSON.stringify(s), STRINGS),
      webUtf8Encode: defineFunction(['s'], (s: string) => hex(new TextEncoder().encode(s)), STRINGS),
      cutUtf16: defineFunction(['s', 'max'], (s: string, max: number) => s.slice(0, max), CUTS, {
        expectedOverride: Object.fromEntries(Object.entries(WHOLE_PAIRS).map(([name, expected]) => [name, { expected, corrected: 'O-5' }])),
      }),
    },
  }
}
