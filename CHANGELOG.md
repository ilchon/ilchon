# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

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
