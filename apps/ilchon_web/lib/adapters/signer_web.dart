import 'dart:convert';

import 'core_js/core_js_bindings.dart';

/// A NIP-59 gift-wrapped rumor verified and decrypted by `core_js`.
final class UnwrappedGift {
  const UnwrappedGift({required this.rumorJson, required this.sealPubkey, required this.wrapId});

  final String rumorJson;
  final String sealPubkey;
  final String wrapId;
}

/// Thin web adapter over [CoreJsBindings] for signing, event verification and NIP-59 wrapping.
final class SignerWeb {
  const SignerWeb(this._bindings);

  final CoreJsBindings _bindings;

  Future<CoreJsResult<String>> signEvent(String unsignedJson) => _bindings.signEvent(unsignedJson);

  Future<CoreJsResult<bool>> verifyRelayEvent(String eventJson, String pubkey, int kind) =>
      _bindings.verifyRelayEvent(eventJson, pubkey, kind);

  Future<CoreJsResult<String>> signRelayList(int kind, List<List<String>> tags, int createdAtS) =>
      _bindings.signRelayList(kind, tags, createdAtS);

  Future<CoreJsResult<String>> wrapWelcome(String rumorJson, String recipientHex) =>
      _bindings.wrapWelcome(rumorJson, recipientHex);

  Future<CoreJsResult<String>> wrapGroupRecovery(String rumorJson, String recipientHex) =>
      _bindings.wrapGroupRecovery(rumorJson, recipientHex);

  Future<CoreJsResult<UnwrappedGift>> unwrapGift(String eventJson) async {
    final result = await _bindings.unwrapGift(eventJson);
    return switch (result) {
      CoreJsOk(:final value) => _parseUnwrappedGift(value),
      CoreJsFailure(:final code) => CoreJsFailure(code),
    };
  }

  /// Verifies the expected pubkey, kind and Schnorr signature of a serialized Nostr event.
  Future<CoreJsResult<bool>> verifyNostrEvent(String eventJson, String expectedPubkey, int expectedKind) =>
      _bindings.verifyNostrEvent(eventJson, expectedPubkey, expectedKind);
}

CoreJsResult<UnwrappedGift> _parseUnwrappedGift(String json) {
  try {
    final decoded = jsonDecode(json);
    if (decoded is! Map<String, Object?>) {
      return const CoreJsFailure(CoreJsErrorCode.loadFailed);
    }
    final rumor = decoded['rumor'];
    final sealPubkey = decoded['seal_pubkey'];
    final wrapId = decoded['wrap_id'];
    if (rumor is! Map<String, Object?> || sealPubkey is! String || wrapId is! String) {
      return const CoreJsFailure(CoreJsErrorCode.loadFailed);
    }
    return CoreJsOk(UnwrappedGift(rumorJson: jsonEncode(rumor), sealPubkey: sealPubkey, wrapId: wrapId));
  } catch (_) {
    return const CoreJsFailure(CoreJsErrorCode.loadFailed);
  }
}
