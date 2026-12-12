# ilchon (일촌)

**Trade bitcoin only with people you have met, and choose which of them see your offer.**

Live demo: https://ilchon.org (early version, trade at your own risk)

Built at **bitcoin++ Seoul 2026** (privacy edition).

## What it does

ilchon is a serverless web app for peer-to-peer bitcoin trades between people who already trust each
other. It is a Flutter web app made for phones: a computer browser is shown a screen that asks you to
open the page on your phone, with a QR code to scan.

1. **Connect in person.** Two people scan each other's one-time QR codes. Only mutual scans create a
   contact ("ilchon", a first-degree connection). Each user names the contact; the name stays on that
   device.
2. **Post an offer.** Buy or sell, in KRW or USD, an amount, a premium over the market price
   (−50% to +50%) and the payment methods you accept (Lightning, on-chain).
3. **Choose who sees it.** The offer goes to all of your active contacts by default. You can exclude
   specific contacts before or after posting. A contact you add while an offer is up is left out of it
   until you turn them on.
4. **See your contacts' offers.** Offers from your contacts appear on your board, sorted by closest
   amount or best premium.
5. **Trade.** Open a private two-person room with the contact. Fiat goes by bank transfer, bitcoin by
   Lightning or on-chain. Mark the trade done when it is finished.
6. **Delete quietly.** Deleting a contact stops all further offers to them. They are not sent a
   withdrawal or any other notice.

## Why Marmot: encrypted rooms and padded messages

| Who | What they see | What stops them |
|---|---|---|
| Relays and anyone who queries them | Not the contents of any message. Room ids, message sizes and send times are visible, so the number of contacts an offer went to and the rooms that are active afterwards can be worked out. Relays also see your IP address (see [`docs/security.md`](docs/security.md)) | Marmot (MLS over Nostr) |
| Contacts you chose for an offer | Your side, currency, amount, premium and payment methods | Nothing (that is the point) |
| Contacts you excluded from an offer | Not the offer. If you exclude them after they received it, they get a `withdraw` notice and cannot tell it from a withdrawal on their own | Per-contact delivery |
| Contacts you deleted | No later offers and no `withdraw`. Their screen keeps the last offer they received, and your device ignores what they send to the old room | Per-contact delivery |
| Non-contacts | Not your offer. Someone who knows your app key can see that it uses Marmot | One-time QR, app-only key |
| Relays that keep your contact list (relay.coinos.io, relay.primal.net, purplerelay.com, relay.nostr.net) | One event of one fixed size, signed by a separate list key, readable only with your key: not who your contacts are, how many, or their names. They see when it changes and your IP address, and a restore from your 12 words asks them for it | NIP-44 to yourself, a list key derived from your key (and so from your 12 words) |

Each relationship is one two-member Marmot (MLS) group. Relays carry only encrypted group messages and
do not see a recipient per message, unlike NIP-17 DMs. Because each relationship is already a group,
later versions can add members to the same room: a mediator both sides agree on, an introducer for
second-degree contacts, or your own extra devices.

There is no ilchon server. The contact list and your names for contacts live on your device and,
encrypted so only your key can read it, on relays chosen for the list.

## How offers are shared

- An offer is sent directly, as one message, into the encrypted two-member Marmot group of each contact
  you chose. Nobody else receives it.
- By default every active contact is chosen. You can exclude a contact before posting, or after; a
  contact excluded after it already received the offer is sent a `withdraw` notice. Comparing notes with
  another contact who still has the offer can reveal the exclusion, and a message already handed to the
  transport before you excluded someone can still arrive.
- Changing or withdrawing an offer sends a new notice to each chosen contact. A finished trade sends a
  `done` notice.
- Offer notices (`offer`, `withdraw`, `done`) are padded to one fixed size class of 384 bytes, so their
  sizes do not reveal the amount, premium or methods. Chat messages, including Lightning invoices and
  on-chain addresses, are padded to the smallest multiple of the chat bucket that holds them (1,536
  bytes).
- A deleted contact is sent no `withdraw` and no further offers. Their screen keeps the last offer they
  received until the two of you link again in a new room, and messages they send to the old room are
  ignored by your device.

## Connection by mutual one-time QR

- Each QR (format version 2) carries your public key, a one-time code, an expiry and a KeyPackage
  reference. It rotates every 30 seconds, and a code is accepted for 2 minutes.
- Both people must scan each other. A contact exists only after both apps verify the code the other
  side issued.
- Knowing someone's public key is never enough to become their contact.
- On a device without a camera, the connect screen can copy a code to paste instead of scanning.

## Key, 12 words and lock

The app makes its own key; it does not ask for your existing Nostr key. The key comes from 12 words
(BIP-39, English word list) on the NIP-06 path `m/44'/1237'/4242'/0/0`. The account is 4242, not 0, so
the same 12 words never give the key another Nostr app would make from them.

A restore with the 12 words makes the same key and fetches your encrypted contact list from the list
relays, so your contacts come back under the names you gave them. One account works on one device at a
time: when your key is restored on another device, the earlier device says so and can no longer be
used.

On first run you choose the lock:

- **Passkey (face or fingerprint):** the lock key comes from the passkey's WebAuthn PRF output.
- **6-digit PIN:** the lock key is PBKDF2-SHA256 (600,000 rounds) of the PIN. Wrong PINs make you wait
  before the next try.

The app locks again after it has been out of view for longer than the auto-lock time: 1, 5, 15 or 30
minutes, 5 by default, chosen in Settings. Locking reloads the page, so the keys leave memory.

Data the app keeps on the phone (the key and its 12 words, contacts and their names, chats, offers,
settings and the Marmot group state) is encrypted under a data key that only the lock can unwrap. See
[`docs/security.md`](docs/security.md) for what is and is not covered.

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

Other specs: LUD-06 and LUD-16 (Lightning address to invoice), asked straight from the browser to your
own wallet service with no proxy; BIP-21, BIP-173 and BIP-350 (mainnet on-chain address check and
`bitcoin:` links). The app never looks up the blockchain.

Relays: `wss://relay.coinos.io`, `wss://nostr.mom`, `wss://nostr.21crypto.ch`,
`wss://relay.us.whitenoise.chat`. Lookup relay: `wss://purplepag.es`. The browser connects only to these
relays, so an invited room or a contact's relay list cannot make it connect to an arbitrary third-party
relay; a room that shares no relay with this list cannot be reached. Contact list relays (only the
encrypted contact list goes there): `wss://relay.coinos.io`, `wss://relay.primal.net`,
`wss://purplerelay.com`, `wss://relay.nostr.net`.

## Known limitations

ilchon hides what you say. It does not hide that you are talking, or when.

- There is no escrow and no dispute resolution: a counterparty can fail to pay.
- Relays, and anyone who queries them, can see room ids, message sizes and send times. That reveals how
  many contacts an offer went to, lets a mutual contact identify the room you share with a friend, and
  shows which rooms are active after an offer. Message contents stay encrypted.
- Relays and the external services the app talks to see your IP address. Nothing in the app hides it;
  use Tor Browser or a VPN if that matters to you.
- Anyone who learns your 12 words can restore your key, your contact list and your rooms.
- This is early software and has not been audited. Do not use it for amounts you cannot afford to lose.

The full list, with what each limit means in practice, is in [`docs/security.md`](docs/security.md).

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

Note: the build served at the public address can be older than the latest `main`.

## Checks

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
