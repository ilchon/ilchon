/**
 * Generates fixed test vectors for `apps/ilchon_web/test/test_realtime/skl-11_conformance_test.dart`
 * so the Dart browser conformance test never implements SHA-256, Schnorr, or NIP-44 itself.
 *
 * Run with: pnpm exec tsx core_js/test/make-skl11-fixtures.ts
 */
import { hexToBytes } from '@noble/hashes/utils.js'
import { getEventHash } from 'applesauce-core/helpers/event'
import { generateSecretKey, getPublicKey } from 'applesauce-core/helpers/keys'
import { PrivateKeySigner } from 'applesauce-signers'
import { secretFromMnemonic } from '../src/seed'

const WORDS_A = 'leader monkey parrot ring guide accident before fence cannon height naive bean'
const WORDS_B = 'abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon about'

const SECRET_HEX_A = secretFromMnemonic(WORDS_A)
const SECRET_HEX_B = secretFromMnemonic(WORDS_B)
const SECRET_BYTES_A = hexToBytes(SECRET_HEX_A)
const SECRET_BYTES_B = hexToBytes(SECRET_HEX_B)
const PUBKEY_A = getPublicKey(SECRET_BYTES_A)
const PUBKEY_B = getPublicKey(SECRET_BYTES_B)

const CREATED_AT = 1767225600

function makeUnsigned(pubkey: string, kind: number, content: string, tags: string[][] = []) {
  const template = { pubkey, created_at: CREATED_AT, kind, tags, content }
  return { id: getEventHash(template), ...template }
}

function flipLastHexChar(hex: string): string {
  const last = hex.at(-1)
  return `${hex.slice(0, -1)}${last === '0' ? '1' : '0'}`
}

async function main() {
  const unsignedEventA = makeUnsigned(PUBKEY_A, 1, 'skl-11 sign event by A')
  const unsignedEventB = makeUnsigned(PUBKEY_B, 1, 'skl-11 sign event by B')
  const badIdEventA = { ...unsignedEventA, id: flipLastHexChar(unsignedEventA.id) }
  const welcomeRumorA = makeUnsigned(PUBKEY_A, 444, 'skl-11 welcome from A to B', [['e', '1'.repeat(64)]])
  const welcomeRumorB = makeUnsigned(PUBKEY_B, 444, 'skl-11 welcome from B to A', [['e', '2'.repeat(64)]])

  // Gift wrap addressed to B whose inner seal (by A) has one hex character flipped in `sig`.
  const sealSigner = new PrivateKeySigner(SECRET_BYTES_A)
  const sealContent = await sealSigner.nip44.encrypt(PUBKEY_B, JSON.stringify(welcomeRumorA))
  const seal = await sealSigner.signEvent({
    kind: 13,
    created_at: CREATED_AT,
    tags: [],
    content: sealContent,
  })
  seal.sig = flipLastHexChar(seal.sig)

  const ephemeral = generateSecretKey()
  const wrapSigner = new PrivateKeySigner(ephemeral)
  const wrapContent = await wrapSigner.nip44.encrypt(PUBKEY_B, JSON.stringify(seal))
  const brokenSealGiftForB = await wrapSigner.signEvent({
    kind: 1059,
    created_at: CREATED_AT,
    tags: [['p', PUBKEY_B]],
    content: wrapContent,
  })
  ephemeral.fill(0)

  const output = {
    wordsA: WORDS_A,
    pubkeyA: PUBKEY_A,
    secretHexA: SECRET_HEX_A,
    wordsB: WORDS_B,
    pubkeyB: PUBKEY_B,
    secretHexB: SECRET_HEX_B,
    unsignedEventAJson: JSON.stringify(unsignedEventA),
    unsignedEventBJson: JSON.stringify(unsignedEventB),
    badIdEventAJson: JSON.stringify(badIdEventA),
    welcomeRumorAJson: JSON.stringify(welcomeRumorA),
    welcomeRumorBJson: JSON.stringify(welcomeRumorB),
    brokenSealGiftForBJson: JSON.stringify(brokenSealGiftForB),
  }

  console.log(JSON.stringify(output, null, 2))
}

main()
