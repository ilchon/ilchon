# ilchon (일촌)

**Trade bitcoin only with people you have met, and choose which of them see your offer.**

The [live demo](https://ilchon.org) serves the earlier hackathon version. This README and the
[security model](docs/security.md) describe the Flutter web release candidate in this repository.

Built at **bitcoin++ Seoul 2026** (privacy edition).

## What it does

ilchon is a serverless web app for peer-to-peer bitcoin trades between people who already trust each
other. Open the Flutter app in Safari (iOS) or Chrome (Android) on your phone and add it to your
home screen. Release builds require the installed home-screen app (`standalone` mode) before you can
create or unlock a profile, since mobile browser tabs and installed apps keep separate data. The
desktop screen on the deployed site shows a QR code to open the app on your phone.

1. **Set up your key.** Create an ilchon key, save its 12 recovery words and set a 6-digit PIN.
   You can also restore an existing Flutter profile from its recovery words. Use a separate bitcoin
   wallet to send and receive bitcoin.
2. **Connect in person.** Open the connect screen and scan each other's one-time QR codes. Both sides
   must provide their code to create a contact ("ilchon", a first-degree connection). You can give
   the contact a private nickname. The app saves the name locally and includes it in the encrypted backup.
3. **Post an offer.** Choose buy or sell, enter an amount in KRW or satoshis (sats), set a premium
   or discount to the reference price (−50% to +50%), and pick the payment methods you accept
   (Lightning, on-chain). The amount stays fixed in the unit you entered while the reference conversion
   updates with the exchange rate. Active offers withdraw automatically after 7 days; to change terms,
   withdraw the current offer and post a new one.
4. **Choose who sees it.** Contacts added in person default to sharing new offers, while contacts
   restored from backup or added while an offer is already up stay excluded until you include them.
   You can toggle per-contact sharing before or after posting.
5. **Trade.** See received offers on the **Offers** tab and open a private two-person room in **Chats**
   (or from **Contacts**). Agree on the amount in chat and share a Lightning invoice or on-chain
   receiving address. Use a bank transfer for fiat. Open the payment request in your wallet or copy it
   there, and check the amount and destination before sending. Both people mark the trade done after
   checking receipt; partial trades deduct the completed amount from the remaining offer automatically,
   and completing the full amount withdraws the offer.
6. **Delete quietly.** Deleting a contact stops new offers to them without sending a withdrawal or
   a deletion notice. The contact keeps messages they already received.

## Why Marmot: encrypted rooms and padded messages

| Who | What they can see | How access is limited |
|---|---|---|
| Relays and anyone who queries public group events | Room IDs, message sizes and event times are visible. These can reveal how many contacts an offer reached and which rooms were active afterwards. Relay operators also see your IP address | Marmot (MLS over Nostr) encrypts the contents |
| Contacts you chose for an offer | Your side, currency, amount, premium and payment methods | As selected by you |
| Contacts you excluded from an offer | Messages they already received or that were in transit. The app attempts a `withdraw` notice if it already handed off the offer | Per-contact delivery |
| Contacts you deleted | Existing messages and offers stay on their device. The app stops sending new offers and ignores their messages in the old room | Per-contact delivery |
| Non-contacts | Not your offer. Someone who knows your app key can see that it uses Marmot | One-time QR, app-only key |
| Relays that keep your contact list (relay.coinos.io, relay.primal.net, purplerelay.com, relay.nostr.net) | One event of one fixed size, signed by a separate list key, readable only with your key: not who your contacts are, how many, or their names. They see when it changes and your IP address, and a restore from your 12 words asks them for it | NIP-44 to yourself, a list key derived from your key (and so from your 12 words) |

Each relationship uses a two-member Marmot (MLS) group. Group events expose a room ID, which relay
operators can associate with subscribers. See the [metadata limits](docs/security.md#network-and-metadata).

There is no ilchon server. The contact list and your names for contacts live on your device and,
encrypted so only your key can read it, on relays chosen for the list.

## How offers are shared

- The app sends the offer separately in each chosen contact's encrypted two-member Marmot group.
- You can exclude a contact before or after posting. The app attempts to send a `withdraw` notice if
  an offer was already handed off for delivery. See the [delivery limits](docs/security.md#network-and-metadata).
- Changes and withdrawals are sent as separate notices. Marking a trade done sends a `done` notice to
  the person you traded with.
- The app pads offer, withdrawal and completion payloads to the same 384-byte size before encryption.
  Chat payloads, including invoices and on-chain addresses, use 1,536-byte buckets.

## Connection by mutual one-time QR

- Each QR (format version 2) carries your public key, a one-time code, an expiry and a KeyPackage
  reference. It rotates every 30 seconds, and a code is accepted for 2 minutes.
- A contact exists only after both apps verify each other's one-time codes. Either person can copy
  and paste a code in place of scanning it.
- Knowing someone's public key is never enough to become their contact.

## Key, 12 words and lock

The app makes its own key from 12 English BIP-39 words, using the NIP-06 path
`m/44'/1237'/4242'/0/0`. The separate account index keeps it distinct from a key derived from the same
words on the default NIP-06 account. Keep these words separate from your bitcoin wallet's backup.

A restore with the 12 words recreates your key and looks for your encrypted contact backup. If the
backup is available, your contacts and their names come back. Choose which restored contacts can
receive new offers. Past chats and offers are local to the old app storage. The earlier installation
stops when it detects the key in use on another device via the relays.

The **6-digit PIN** is the lock option in the Flutter release candidate. The lock derives its key with
PBKDF2-HMAC-SHA256 (600,000 iterations) and applies a waiting period after repeated wrong attempts.

The app locks again after it has been out of view for longer than the auto-lock time: 1, 5, 15 or 30
minutes, 5 by default, chosen in Settings. Locking reloads the page to discard the unlocked session.

The app encrypts private records in browser storage, including the 12 words, contacts, chats, offers
and Marmot group state. Installed mode asks the browser to keep the data in persistent storage after
profile setup. Keep your recovery words even if that request succeeds. See the
[storage and recovery limits](docs/security.md#lock-and-storage).

## NIPs and specs used

| NIP | Used for |
|---|---|
| NIP-01 | Events, signatures, relay protocol |
| NIP-06 | Key from 12 words (account 4242) |
| NIP-19 | npub display of your own app key |
| NIP-44 | Self-encrypted contact list |
| NIP-59 | Gift wrap (kind 1059) for Marmot Welcomes |
| NIP-65 | Relay list (kind 10002) |
| NIP-17 | Inbox relay list (kind 10050) |
| NIP-78 | Contact list event (kind 30078) under a separate list key |

Marmot: KeyPackage (kind 30443), Welcome (kind 444 inside NIP-59), group message (kind 445). Marmot runs
through MDK compiled to WebAssembly (`ilchon_mdk_wasm`).

Other payment formats: BOLT 11 for Lightning invoices and BIP-21, BIP-173 and BIP-350 for mainnet
on-chain address checks and `bitcoin:` links. Payment happens in your wallet.

Relays: `wss://relay.coinos.io`, `wss://nostr.mom`, `wss://nostr.self-determined.de`,
`wss://relay.us.whitenoise.chat`. Lookup relay: `wss://purplepag.es` (with fallback to the configured
message relays above when unavailable or missing peer relay lists). Marmot connections are limited to
these configured relays, so a room with no shared message relay cannot be reached. Encrypted contact
list relays: `wss://relay.coinos.io`, `wss://relay.primal.net`,
`wss://purplerelay.com`, `wss://relay.nostr.net`.

## Known limitations

This early software has not been audited. Trades have no escrow or payment verification. Encryption
protects message contents, while relays can still see your IP address and traffic metadata. See
[`docs/security.md`](docs/security.md) for trading, metadata, device storage and recovery limits.

## Run locally

Requires Node 24 (see `.node-version`), pnpm (the version in `package.json`) and the Flutter SDK pinned
in `.fvmrc`. `bash tool/pinned.sh dart|flutter` runs that pinned SDK.

```sh
pnpm i
pnpm build:core-js:web
cd apps/ilchon_web
bash ../../tool/pinned.sh flutter run -d chrome --dart-define=ILCHON_BUILD=dev
```

`pnpm build:core-js:web` writes the `core_js` bundle the web app loads; run it again after any change
under `core_js/src`. A deploy build (`flutter build web` with `ILCHON_BUILD=deploy`) also needs the MDK
WebAssembly release files; see [`apps/ilchon_web/README.md`](apps/ilchon_web/README.md).

## Checks

For a focused test, the CI sequence, and what to include in a pull request, see [Testing ilchon](TESTING.md).

```sh
pnpm check:dart
pnpm check:flutter
```

`pnpm check:dart` formats, analyzes and tests the Dart packages and `tool/`, including the architecture
check, on the Dart VM and in Chrome. `pnpm check:flutter` tests the Flutter members
(`packages/ilchon_design`, `packages/ilchon_features`, `apps/ilchon_web`) and runs the browser tests in
Chrome compiled to JavaScript and to Wasm. Browser end-to-end runs are described in
[`tool/e2e_web/README.md`](tool/e2e_web/README.md).

## Project layout

| Path | What it holds |
|---|---|
| `packages/ilchon_core` | Domain rules, the app core, ports and the storage format (pure Dart) |
| `packages/ilchon_features` | Screens, view models and translations |
| `packages/ilchon_design` | Design tokens, theme and shared widgets |
| `packages/ilchon_marmot_host` | The Marmot transport that runs MDK |
| `packages/ilchon_mdk_web` | Browser relay connections and host lifecycle for MDK |
| `apps/ilchon_web` | The Flutter web app: web adapters and composition |
| `core_js` | Browser code for storage, the lock vault, the 12-word identity and the QR camera |

How the parts fit together: [`docs/architecture-dart.md`](docs/architecture-dart.md). What the app
protects and what it does not: [`docs/security.md`](docs/security.md).

## Credits

- UI tokens (colors, type, spacing) follow the open-source
  [Coconut Design System](https://github.com/noncelab/coconut_design_system) (MIT). ilchon is **not** a
  Nonce Lab or Coconut Wallet product.
- Transport by MDK (Marmot over Nostr), compiled to WebAssembly.
- Crypto in `core_js` from `@noble/curves`, `@noble/hashes`, `@scure/bip39`, `@scure/base` and the
  browser's WebCrypto.

## License

MIT
