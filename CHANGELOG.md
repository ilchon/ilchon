# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added

- Offers denominated in satoshis, with a fiat quote currency used only for the reference conversion and sats quick-add amounts in the offer sheet.
- Per-contact sharing defaults that decide which contacts receive a newly posted offer.
- Automatic withdrawal of active offers 7 days after they are posted.
- Exchange rate freshness (`RateFreshness`, `RateSnapshot`) in `ilchon_core`, with warnings and a retry action in the offer sheet and trade room when the rate is stale or unavailable.

### Changed

- New web profiles use the MDK browser session for message delivery and retries. Existing profiles keep their saved rooms and transport.
- Replaced the unreachable default message relay `wss://nostr.21crypto.ch` with `wss://nostr.self-determined.de`.
- Bottom navigation now has three tabs (contacts, offers, chats) with an unread badge on chats.
- Offer and trade amounts persist an `SATS` currency code and an optional `quoteCurrency` for sats offers; existing fiat records read unchanged.

### Fixed

- Resume interrupted QR pairing and recover message delivery status after a restart or relay outage.
- Dialogs expose the dialog semantics role to screen readers.
- An active toast is dismissed before the offer sheet opens.

## [0.2.0] - 2026-12-15

### Added

- Multi-relay lookup fallback with NIP-01 signature verification and future timestamp guards so peer discovery does not depend on a single lookup relay.
- Contact list backup health card with read-back verification across backup relays plus optional authenticated encrypted backup file export and restore.
- `IlchonText` word-preserving Korean text layout component with clean accessibility labels.
- Expanded `CoconutCopyTextContainer` adoption across recovery word setup/view, peer connection codes, and room payment cards.
- Product version verification (`tool/version.dart`) and build number (`ILCHON_BUILD_NUMBER`) propagation into web release builds and Settings About.

### Changed

- Updated `IlchonFixedBottomBar`, `IlchonPinPad` shake animation, icons, segmented control, chips, toggles, and text field clear targets to Coconut design tokens and touch standards.
- Improved narrow-screen layout flexibility for the header relay status indicator and camera scan tab semantics.

## [0.1.0] - 2026-12-12

### Added

- Initial public Flutter web client for direct face-to-face QR contact linking, encrypted offer exchange, and Bitcoin trade rooms over Nostr relays.
- Payment rules and reference vectors for amounts, currencies, BOLT11 invoices, and on-chain `bitcoin:` links in `ilchon_core`.
- Reference vector file reader in `ilchon_testkit`.
