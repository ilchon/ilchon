# Security model

This document describes the Flutter web release candidate. It talks over Marmot (MLS over Nostr)
through MDK compiled to WebAssembly. It is early software built on a changing Marmot spec, and it has
not been audited. Do not use it for amounts you cannot afford to lose.

## What it promises

1. **The app sends an offer only to selected contacts.** It sends a separate offer message into each
   selected contact's encrypted two-member Marmot group. Active contacts are included by default.
   Contacts added while an offer is up and contacts restored from backup start excluded. If an offer
   was already handed off for delivery when you exclude someone, the app attempts a `withdraw` notice.
2. **Deleting a contact stops new offers to them.** The app cancels pending delivery where possible,
   sends no new offer or withdrawal, and ignores their messages in the old room.
3. **Contact setup requires both one-time codes.** Both sides must provide and verify the other's code
   by scanning the QR or pasting the code. A public key alone is insufficient.
4. **Offer and chat contents are end-to-end encrypted.** They travel in a two-member Marmot (MLS)
   group. The app pads offer, withdrawal and completion payloads to a fixed size before encryption
   to avoid exposing their terms through payload length. Chat payloads are padded in larger buckets.
5. **Marmot uses a relay allowlist.** Room traffic stays on the configured message relays and relay
   list lookups query `wss://purplepag.es` first, falling back to configured message relays only if
   needed, while verifying NIP-01 signatures on fetched relay lists. An invited room or a contact's relay list cannot
   cause a connection to a relay outside the allowlist. The encrypted contact backup uses its own
   configured relays.
6. **ilchon creates a key for this app.** The app uses its own 12 BIP-39 words and account 4242 of the
   NIP-06 path. It asks for ilchon recovery words when restoring a profile.
7. **Private browser records are encrypted at rest.** The 6-digit PIN protects the data key. The app
   reloads after the auto-lock time out of view to discard the unlocked session. The support log
   records diagnostic categories and status and applies redaction before copying.

## What it does not protect against

ilchon hides what you say. It does not hide that you are talking, or when.

### Trust and trading

- A counterparty who does not pay, or who relays someone else's money. There is no escrow and no dispute
  resolution. The app does not check where incoming fiat came from: check that the bank sender name is
  your contact's own.
- The app cannot tell whether an invoice was paid or an on-chain payment arrived; it does not look at
  the blockchain. Compare the amount on the card with the deposit you received.
- The app verifies both codes. Two people can exchange them remotely, so a successful connection
  does not prove you met in person.

### Network and metadata

- **Relay visibility.** Relay operators see your IP address and connection times.
  Public group events reveal room IDs, message sizes and event timestamps. Relays carrying invitations
  can also see their timing. The app provides no IP hiding.
- **How many contacts an offer went to.** Posting, changing or withdrawing an offer sends one message to
  each relevant contact. The messages belong to the same padded size class and expose room IDs. On
  relays that serve these events without authentication, someone who can identify a burst, for example
  a contact who got the offer, may be able to count the destinations without learning the contents.
  Timing, retries, and which relays answer affect what an observer can infer.
- **The room you share with another person.** A contact who receives offers from both you and another
  person can compare the room IDs associated with each offer. If both offers went to the room between
  you and that person, the shared ID can reveal that room and let the observer watch later activity.
- **Which rooms are active after an offer.** Anyone who has collected your room IDs can watch which of
  them carry messages later, how many and when. Offer notices and chat messages use different padded
  size classes, so the two can be told apart.
- **What a relay operator can link.** The app subscribes to room messages and invitations addressed
  to its app key over a shared connection to each message relay. An operator can associate the IP
  address and app key with the room IDs subscribed to on that relay. If both devices subscribe there,
  the operator can associate both app keys with the same room.
- **Exclusion can be noticed.** A `withdraw` notice looks the same whether you excluded the recipient
  or withdrew the offer. Comparing with a contact who still has the offer can reveal the exclusion.
  A message already handed off to the transport can still arrive.
- **A deleted contact keeps what they already have.** Deleting someone cannot erase messages or offers
  already on their device. A message already handed off can also still arrive.
- **Rooms that share no message relay with the app's list.** An invited room needs at least one
  message relay from the configured list to be reached.
- **Connecting by QR looks up the other person.** The app reads the other person's relay lists from the
  lookup relay (falling back to configured message relays when needed) and their KeyPackage, so those relays can see which public key you looked up, right
  before you invite it.
- **Contact list relays.** The four list relays (relay.coinos.io, relay.primal.net, purplerelay.com,
  relay.nostr.net) see your IP address when the encrypted contact list is stored or restored, and when
  it changes. relay.coinos.io is both a chat relay and a list relay, so its operator can link the two.
- **External services.** The exchange price APIs and the host that serves the app see your IP address
  when the app connects. Any payment data you share with your wallet is governed by that wallet.

### Lock and storage

- Anyone holding your unlocked phone sees everything, and a tampered build of the app could read
  everything.
- Someone who can use a copy of the browser's full profile and its stored device key can try to guess
  the 6-digit PIN offline. Waiting periods apply to attempts inside the app.
- Auto-lock counts only time out of view: an app left open in front stays unlocked.
- While backgrounded, the Android OS task switcher (Recents) can retain a snapshot of the last displayed
  screen because web apps cannot enable OS-level screenshot blocking (`FLAG_SECURE`). The app covers the view
  when hidden and shows the lock screen after the auto-lock timeout, which can happen after the OS captures
  the snapshot.
- The number and size of stored records are visible. Some app preferences, such as the theme, and
  storage-format metadata are available before unlock.
- The deployed app runs only after installing it to your home screen (`standalone` mode), keeping its
  storage separate from mobile browser tabs, and requests persistent browser storage after profile
  setup. The browser can decline the request, and clearing its app data can still remove the local
  profile.

### Recovery and usability

- Anyone who learns your 12 words can act as you and read an available encrypted contact backup. Your
  first installation stops when it detects the same key in use elsewhere through the relays. Detection
  depends on relay connectivity and can be delayed.
- The 12 words recreate the key. Your contacts and their names can be recovered if the encrypted list
  is available. The app tries multiple relays because any relay may drop the list or become unavailable.
  Restore can reopen contact rooms for new messages, without bringing back past chats or offers. You
  must choose which recovered contacts can receive your new offers.
- If you forget your PIN, resetting the app clears its local profile. Keep the 12 words before
  resetting, uninstalling or clearing browser data.
- ilchon needs an internet connection for relays and reference prices.
- Offline asset caching: deploy builds generate a service worker (`sw.js`) that stores the app's own
  files, and keeps the MDK WebAssembly files once the app has loaded them, so the page can reload without
  a network once those files are cached. Nostr relay and price requests still need a connection.

### Browser hardening

The Flutter deploy build supplies an enforced Content Security Policy from
[`apps/ilchon_web/web/_headers`](../apps/ilchon_web/web/_headers), together with `X-Frame-Options`,
`Referrer-Policy: no-referrer`, `X-Content-Type-Options`, `Cross-Origin-Opener-Policy`,
`Permissions-Policy` (camera for this site only) and `Strict-Transport-Security`. The policy allows
network connections to any `https:` or `wss:` address. The app enforces the relay allowlist.

## Reporting a vulnerability

See [`SECURITY.md`](../SECURITY.md). Never post your 12 words, PIN or keys anywhere.
