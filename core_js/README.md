# core_js

The TypeScript code the Flutter web app calls for storage, the lock vault, the 12-word identity,
Nostr profile checks and the QR camera. The Flutter side is `apps/ilchon_web/lib/adapters/core_js/`.

`src/facade.ts` is the only door. Every entry returns `{ok:true,value}` or `{ok:false,code}` and never
throws or rejects; a failure carries a code from a closed set and nothing else (no message, argument or
event content). An argument made of several values is a JSON string; a lone byte string is a `Uint8Array`.
Bytes inside JSON are unpadded base64url. Event times are Unix seconds, waits are whole milliseconds.

`src/entry.ts` is the bundle entry: it sets `globalThis.ilchonCoreReady` to a Promise of `S(API)`. The page
checks `apiVersion === 1` before it opens any adapter.

Build the bundle with `pnpm build:core-js`. It writes `apps/ilchon_web/test/core_js.js`, which is not
committed; the browser test `apps/ilchon_web/test/test_realtime/core_js_envelope_test.dart` loads it from there, as
`flutter test` serves static files from `test/`.

For the dev server and `flutter build web`, run `pnpm build:core-js:web`. It writes `apps/ilchon_web/web/core_js.js`
(gitignored), which `apps/ilchon_web/web/index.html` loads. Run it again after any change under `core_js/src`.

Entries marked `planned` are in the contract but not exposed by the facade yet.

| Entry | Arguments | Success | Failure codes | State |
|---|---|---|---|---|
| `ilchonCoreReady` | — | Promise of `S(API)` | load-failed | ready |
| `apiVersion` | — | sync integer `1` | — | ready |
| `subscribe(kind, cb)` | `"qr"`, function | sync `S(stop function)` | bad-input | ready |
| `kvGet(table, key)` | string, string | `S(Uint8Array or null)` | bad-input, storage-damaged, storage-unavailable | ready |
| `kvKeys(table, prefix)` | string, string | `S(JSON string array)` | bad-input, storage-damaged, storage-unavailable | ready |
| `kvWrite(table, batch)` | string, JSON | `S(null)` | bad-input, storage-damaged, storage-unavailable, storage-quota, reloadRequired | ready |
| `vaultLock(table)` | string | `S(null)` | bad-input, storage-unavailable | ready |
| `metaGet(name)` | `schema`, `snapshot` or `replaced` | `S(bytes or null)` | bad-input, storage-damaged, storage-unavailable | ready |
| `metaHasData()` | — | `S(boolean)` | storage-unavailable | ready |
| `metaMarkReplaced()` | — | `S(null)` | storage-unavailable, storage-quota | unlocked |
| `metaCaptureSnapshot(names)` | JSON array of record names | `S(JSON map of sealed names to base64url ciphertext)` | bad-input, storage-damaged, storage-unavailable | unlocked |
| `metaOpenSnapshot(entries)` | JSON map returned by capture | `S(JSON map of names to base64url record bytes)` | storage-damaged, storage-unavailable | unlocked |
| `metaRestoreSnapshot(entries, added, schema)` | capture JSON, JSON array, Uint8Array | `S(null)` | bad-input, storage-damaged, storage-unavailable, storage-quota | unlocked |
| `metaPutSnapshot(bytes)` | Uint8Array | `S(null)` | bad-input, storage-unavailable, storage-quota | ready |
| `metaDeleteSnapshot()` | — | `S(null)` | storage-unavailable | ready |
| `metaMigrate(ops, schema)` | string (JSON array), Uint8Array | `S(null)` | bad-input, storage-unavailable, storage-quota, reloadRequired | ready |
| `vaultStatus()` | — | `S(JSON {choice,waitUntil} or null)` | storage-damaged, storage-unavailable, storage-format | ready |
| `vaultPasskeySupported()` | — | `S(bool)` | storage-unavailable | ready |
| `vaultCreate(choice, initial, schema)` | JSON, JSON, Uint8Array | `S(table)` | bad-input, lock errors, storage errors, identity-exists | ready |
| `vaultUnlock(proof)` | JSON | `S(table)` | bad-input, lock errors, storage errors | ready |
| `vaultVerify(proof)` | JSON | `S(null)` | bad-input, lock errors, storage errors | ready |
| `vaultRelock(choice)` | JSON | `S(null)` | bad-input, lock errors, storage errors | ready |
| `vaultWipe()` | — | `S(null)` | reset-failed | ready |
| `startGet()` | — | sync ceremony string | consumed by vaultUnlock or vaultVerify | ready |
| `startCreate()` | — | sync ceremony string | consumed by vaultCreate or vaultRelock | ready |
| `deriveIdentity(mnemonic)` | 12 words | `S(JSON {handle,pubkey})` | bad-input, crypto-failed | ready |
| `forgetIdentity(handle)` | string | `S(null)` | bad-input | ready |
| `verifyNostrProfile(event, expectedPubkey)` | JSON, hex string | `S(bool)` | bad-input | ready |
| `qrStart(videoElementId)` | string | `S(null)` | bad-input, camera-denied, camera-cancelled, camera-unavailable | ready |
| `qrStop()` | — | `S(null)` | — | ready |
| `qrModules(text)` | string | sync `S(JSON {size,rows})`, one "0"/"1" string per row | bad-input | ready |
| `fetchRecords()` | — | `S(JSON array of {url,answered,body,created_at})` | not-allowed, crypto-failed | ready |
| `fetchRecordsFor(handle)` | string | `S(JSON {body})` | bad-input, network, corrupt | ready |
| `publishRecords(payload, createdAt, to)` | bytes, number, JSON | `S(JSON array of accepting servers)` | bad-input, not-allowed, record-too-large, stale-record, crypto-failed | ready |
| `signEvent(unsigned)` | JSON | `S(signature hex)` | bad-input, not-allowed, crypto-failed | ready |
| `wrapWelcome(rumor, recipient)` | JSON, hex string | `S(JSON event)` | bad-input, not-allowed, crypto-failed | ready |
| `wrapGroupRecovery(rumor, recipient)` | JSON kind 1159, hex string | `S(JSON event)` | bad-input, not-allowed, crypto-failed | ready |
| `signRelayList(kind, tags, createdAtS)` | kind 10002 or 10050, JSON tags, seconds | `S(JSON event)` | bad-input, not-allowed, crypto-failed | ready |
| `verifyRelayEvent(event, author, kind)` | JSON, hex string, kind 10002, 10050 or 30443 | `S(bool)` | bad-input | ready |
| `unwrapGift(event)` | JSON | `S(JSON {rumor,seal_pubkey,wrap_id})` | bad-input, not-allowed, invalid-gift | ready |

`S(x)` is a success envelope with value `x`. Secret keys, PINs and PRF output are never returned.

`body` in the record results is the decrypted list bytes as unpadded base64url, or null when a server answered without a list.
