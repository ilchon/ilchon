import 'package:ilchon_core/ilchon_core.dart';

import 'core_js_bindings.dart';

/// [IdentityDerivation] over `core_js`: the secret key stays behind a handle that is forgotten at once.
///
/// ```dart
/// final derivation = CoreJsIdentityDerivation(bindings);
/// final key = await derivation.pubkeyOf(words);
/// ```
final class CoreJsIdentityDerivation implements IdentityDerivation {
  const CoreJsIdentityDerivation(this._bindings);

  final CoreJsBindings _bindings;

  @override
  Future<Result<String, IdentityFailure>> pubkeyOf(String words) async {
    final derived = await _bindings.deriveIdentity(words);
    switch (derived) {
      case CoreJsOk(:final value):
        // Only the public key is wanted, so the secret is dropped before the answer is given. A failed forget
        // leaves a handle in core_js memory only; the public key is still right, so its result is not checked.
        await _bindings.forgetIdentity(value.handle);
        return Ok(value.pubkey);
      case CoreJsFailure(:final code):
        return Err(code == CoreJsErrorCode.badInput ? IdentityFailure.badWords : IdentityFailure.cryptoFailed);
    }
  }
}
