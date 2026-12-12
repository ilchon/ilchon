# Security model

ilchon is a Flutter web app that talks over Marmot (MLS over Nostr) through MDK compiled to WebAssembly.
It is early software built on a changing Marmot spec, and it has not been audited. Do not use it for
amounts you cannot afford to lose.

## What it promises

1. **An offer reaches only the contacts you chose.** It is sent as one message into the encrypted
   two-member Marmot group of each chosen contact (by default all active contacts; a contact added
   while the offer is up stays excluded until you include them). A contact you exclude before posting
   never receives it; a contact you exclude afterwards is sent a `withdraw` notice, which on its own
   looks the same as a withdrawal.
2. **Deleting a contact stops all further offers to them.** A deleted contact is sent no `withdraw` and
   no new offer, and your device ignores messages they send to the old room.
3. **Only people you scanned in person become contacts.** Both sides must scan each other's one-time QR;
   a public key alone is never enough.
4. **Relays and other outsiders do not see content.** Every message is end-to-end encrypted in a
   two-member Marmot (MLS) group. Offer notices are padded to one fixed size class, and chat messages to
   multiples of one bucket size, so sizes do not reveal amounts, premiums or methods.
5. **Your browser connects only to the app's relays.** Relay connections are limited to the app's relay
   list and the lookup relay (`wss://purplepag.es`), so an invited room or a contact's relay list cannot
   make your browser connect to an arbitrary third-party relay.
6. **The app key is separate from any other Nostr identity.** It is made from its own 12 words (BIP-39)
   on account 4242 of the NIP-06 path, so the same words never give the key another Nostr app would
   make, and the app never asks for an existing Nostr key.
7. **Data on the phone is encrypted at rest, and the support log holds nothing about trades or people.**
   The app's records are sealed with a data key that only the lock (passkey PRF or 6-digit PIN) can
   unwrap. The app locks after the auto-lock time out of view and reloads so keys leave memory. In the
   support log, keys, amounts, addresses, links and the 12 words are masked or reduced to fixed
   categories.

## What it does not protect against

ilchon hides what you say. It does not hide that you are talking, or when.

### Trust and trading

- A counterparty who does not pay, or who relays someone else's money. There is no escrow and no dispute
  resolution. The app does not check where incoming fiat came from: check that the bank sender name is
  your contact's own.
- The app cannot tell whether an invoice was paid or an on-chain payment arrived; it does not look at
  the blockchain. Compare the amount on the card with the deposit you received.
- Two people can connect over a video call by showing QR codes, without meeting.
- The legal boundaries of a peer-to-peer bitcoin trading tool in Korea have not been checked.

### Network and metadata

- **Relays and the networks in between.** They see your IP address, connection times, room ids, message
  sizes and send times, and the timing of invitations. There is no Tor or other IP hiding in the app; use
  Tor Browser or a VPN if that matters to you.
- **How many contacts an offer went to.** Posting, changing or withdrawing an offer sends one message to
  each contact you chose. The messages belong to the same padded size class and leave within about a
  second of each other, each with its room id in the clear. Public relays answer queries without
  authentication, so someone who knows roughly when you posted (such as a contact who received the
  offer) can list the room ids in that burst and count them, without reading the contents or knowing who
  is behind each room id.
- **The room you share with a mutual contact.** If one person is a contact of both you and a friend of
  yours and receives offers from both of you, they can collect your room ids and your friend's room ids.
  The id that appears in both lists is the room between you and your friend, letting them watch when
  messages are sent in that room (without reading contents or knowing whether a trade took place).
- **Which rooms are active after an offer.** Anyone who has collected your room ids can watch which of
  them carry messages later, how many and when. Offer notices and chat messages use different padded
  size classes, so the two can be told apart.
- **What a relay operator can link.** Your app listens for all of your rooms, and for invitations
  addressed to your app key, over one connection per relay. Each relay you use can therefore link your
  app key, your IP address and all of your room ids, and can see which two app keys share a room. The
  app key is used only by ilchon and is not tied to any other Nostr identity.
- **Exclusion can be noticed.** A contact you exclude after they received an offer gets a `withdraw`
  notice. They cannot tell exclusion from withdrawal on their own, but comparing with another contact
  who still has the offer can reveal it. A message already handed to the transport before you excluded
  someone can still arrive.
- **A deleted contact keeps what they already have.** Their screen keeps the last offer they received
  until the two of you link again in a new room.
- **A restore on another device is not shown to contacts.** When a channel reopens after a 12-word
  restore, the app does not draw a "connection reopened" line in the chat. A contact therefore cannot
  tell from the app alone that someone restored your 12 words on another device.
- **Rooms that share no relay with the app's list.** Because the browser connects only to the app's
  relays and the lookup relay, an invited room that uses none of them cannot be reached and stalls.
- **Connecting by QR looks up the other person.** The app reads the other person's relay lists from the
  lookup relay and their KeyPackage, so those relays can see which public key you looked up, right
  before you invite it.
- **Contact list relays.** The four list relays (relay.coinos.io, relay.primal.net, purplerelay.com,
  relay.nostr.net) see your IP address when the encrypted contact list is stored or restored, and when
  it changes. relay.coinos.io is both a chat relay and a list relay, so its operator can link the two.
- **External services.** The exchange price APIs, your Lightning address service and the host that
  serves the app see your IP address when the app talks to them. Your Lightning address service also
  sees the time and the amount of each invoice request.

### Lock and storage

- Anyone holding your unlocked phone sees everything, and a tampered build of the app could read
  everything.
- A rooted or jailbroken phone from which the browser's whole storage is taken: a 6-digit PIN can then
  be guessed offline. A passkey lock does not have this weakness, since the passkey's PRF output never
  leaves the authenticator.
- Auto-lock counts only time out of view: an app left open in front stays unlocked.
- The number and size of stored records are visible.

### Recovery and usability

- Anyone who learns your 12 words can restore your key, your contact list and your rooms. Your first
  phone then stops and says the key was restored on another device.
- Losing the phone or clearing storage without the 12 words loses everything. A restore brings back the
  key and the contact list, not past chats or offers. Public relays can delete what they hold, so a
  restore of the contact list is not guaranteed; it is kept on four list relays for that reason.
- ilchon needs an internet connection for relays, prices and Lightning invoices.
- Offline asset caching: deploy builds generate a service worker (`sw.js`) that stores the app's own
  files, and keeps the MDK WebAssembly files once the app has loaded them, so the page can reload without
  a network. Nostr relays and price and Lightning lookups still need a connection.

### Browser hardening

The deploy site sends an enforced Content Security Policy (`Content-Security-Policy`, not
`Content-Security-Policy-Report-Only`) from
[`apps/ilchon_web/web/_headers`](../apps/ilchon_web/web/_headers), together with `X-Frame-Options`,
`Referrer-Policy: no-referrer`, `X-Content-Type-Options`, `Cross-Origin-Opener-Policy`,
`Permissions-Policy` (camera for this site only) and `Strict-Transport-Security`. The policy allows
network connections to any `https:` or `wss:` address, so the relay restriction above is enforced by the
app, not by the browser.

## Reporting a vulnerability

See [`SECURITY.md`](../SECURITY.md). Never post your 12 words, PIN or keys anywhere.
