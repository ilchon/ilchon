import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:typed_data';

/// The one API version this build of the app speaks.
const int supportedCoreJsApiVersion = 1;

/// The closed set of failure codes `core_js` puts in a failure envelope.
enum CoreJsErrorCode {
  badInput('bad-input'),
  loadFailed('load-failed'),
  storageUnavailable('storage-unavailable'),
  storageQuota('storage-quota'),
  storageDamaged('storage-damaged'),
  storageFormat('storage-format'),
  reloadRequired('reloadRequired'),
  resetFailed('reset-failed'),
  identityExists('identity-exists'),
  notAllowed('not-allowed'),
  invalidChoice('invalid-choice'),
  weakPin('weak-pin'),
  wrongPin('wrong-pin'),
  pinWait('pin-wait'),
  passkeyCancelled('passkey-cancelled'),
  passkeyConfirm('passkey-confirm'),
  prfUnsupported('prf-unsupported'),
  corrupt('corrupt'),
  network('network'),
  recordTooLarge('record-too-large'),
  staleRecord('stale-record'),
  cryptoFailed('crypto-failed'),
  invalidGift('invalid-gift'),
  cameraDenied('camera-denied'),
  cameraCancelled('camera-cancelled'),
  cameraUnavailable('camera-unavailable');

  const CoreJsErrorCode(this.wire);

  /// The code as it appears in the envelope.
  final String wire;

  /// A code outside the closed set is a broken `core_js`, reported as [loadFailed].
  static CoreJsErrorCode parse(String? wire) {
    for (final code in values) {
      if (code.wire == wire) return code;
    }
    return loadFailed;
  }
}

/// The outcome of one `core_js` call. Calls never throw; a failure carries only a code.
sealed class CoreJsResult<T> {
  const CoreJsResult();
}

final class CoreJsOk<T> extends CoreJsResult<T> {
  const CoreJsOk(this.value);
  final T value;
}

final class CoreJsFailure<T> extends CoreJsResult<T> {
  const CoreJsFailure(this.code);
  final CoreJsErrorCode code;
}

/// What `vaultStatus` reports about an existing vault: the lock kind and the first moment a PIN try is taken.
final class CoreJsVaultStatus {
  const CoreJsVaultStatus({required this.kind, required this.waitUntilMs});

  /// `pin`, `passkey` or `none`.
  final String kind;

  /// Epoch milliseconds; 0 when the next try is taken now.
  final int waitUntilMs;
}

/// A derived account: [handle] stands for a secret key that never leaves `core_js`.
final class CoreJsIdentity {
  const CoreJsIdentity({required this.handle, required this.pubkey});
  final String handle;
  final String pubkey;
}

@JS('ilchonCoreReady')
external JSPromise<JSObject>? get _ilchonCoreReady;

/// How long the page may take to publish `ilchonCoreReady` before the start is given up.
const _loadTimeout = Duration(seconds: 20);

/// The `core_js` API object of the page, called through its envelopes.
final class CoreJsBindings {
  CoreJsBindings._(this._api);

  /// Wraps an already obtained API object. Use [load] in the app.
  CoreJsBindings.fromApi(JSObject api) : _api = api;

  final JSObject _api;

  /// Waits for `globalThis.ilchonCoreReady` and checks `apiVersion`. Any problem is [CoreJsErrorCode.loadFailed].
  static Future<CoreJsResult<CoreJsBindings>> load() async {
    try {
      final ready = _ilchonCoreReady;
      if (ready == null) return const CoreJsFailure(CoreJsErrorCode.loadFailed);
      final envelope = _envelopeOf(await ready.toDart.timeout(_loadTimeout));
      if (envelope is! CoreJsOk<JSObject>) {
        return const CoreJsFailure(CoreJsErrorCode.loadFailed);
      }
      final api = envelope.value.getProperty<JSAny?>('value'.toJS);
      if (!api.isA<JSObject>()) {
        return const CoreJsFailure(CoreJsErrorCode.loadFailed);
      }
      final version = (api as JSObject).getProperty<JSAny?>('apiVersion'.toJS);
      if (!version.isA<JSNumber>() || (version as JSNumber).toDartInt != supportedCoreJsApiVersion) {
        return const CoreJsFailure(CoreJsErrorCode.loadFailed);
      }
      return CoreJsOk(CoreJsBindings._(api));
    } catch (_) {
      return const CoreJsFailure(CoreJsErrorCode.loadFailed);
    }
  }

  /// Registers [onValue] for texts read by the QR camera. The result's value stops this callback.
  CoreJsResult<void Function()> subscribeQr(void Function(String text) onValue) {
    void forward(JSObject event) {
      final value = event.getProperty<JSAny?>('value'.toJS);
      if (value.isA<JSString>()) onValue((value as JSString).toDart);
    }

    return _callSync('subscribe', ['qr'.toJS, forward.toJS], _readStopFunction);
  }

  Future<CoreJsResult<CoreJsIdentity>> deriveIdentity(String mnemonic) async {
    final result = await _call('deriveIdentity', [mnemonic.toJS], _readString);
    return switch (result) {
      CoreJsOk(:final value) => _identity(value),
      CoreJsFailure(:final code) => CoreJsFailure(code),
    };
  }

  Future<CoreJsResult<void>> forgetIdentity(String handle) => _call('forgetIdentity', [handle.toJS], _readNothing);

  /// Verified, decrypted list copies as JSON, including unanswered servers.
  Future<CoreJsResult<String>> fetchRecords() => _call('fetchRecords', const [], _readString);

  /// The newest recovery list as JSON `{body}`, using only the temporary identity.
  Future<CoreJsResult<String>> fetchRecordsFor(String handle) => _call('fetchRecordsFor', [handle.toJS], _readString);

  /// Publishes a snapshot of the plaintext bytes to the answered list servers.
  Future<CoreJsResult<List<String>>> publishRecords(Uint8List payload, int createdAtS, Set<String> to) => _call(
    'publishRecords',
    [base64Url.encode(payload).replaceAll('=', '').toJS, createdAtS.toJS, jsonEncode(to.toList()).toJS],
    _readStringList,
  );

  /// Seals [payload] as an authenticated JSON backup file using the unlocked list key.
  Future<CoreJsResult<String>> exportBackupFile(Uint8List payload, int createdAtS) =>
      _call('exportBackupFile', [base64Url.encode(payload).replaceAll('=', '').toJS, createdAtS.toJS], _readString);

  /// Verifies and decrypts [fileText] under the unlocked list key, returning unpadded base64url bytes.
  Future<CoreJsResult<String>> openBackupFile(String fileText) => _call('openBackupFile', [fileText.toJS], _readString);

  /// Verifies and decrypts [fileText] under a temporary derived [handle], returning unpadded base64url bytes.
  Future<CoreJsResult<String>> openBackupFileFor(String handle, String fileText) =>
      _call('openBackupFileFor', [handle.toJS, fileText.toJS], _readString);

  /// Whether [eventJson] is a kind 0 event of [expectedPubkey] with a valid signature.
  Future<CoreJsResult<bool>> verifyNostrProfile(String eventJson, String expectedPubkey) =>
      _call('verifyNostrProfile', [eventJson.toJS, expectedPubkey.toJS], _readBool);

  Future<CoreJsResult<void>> qrStart(String videoElementId) => _call('qrStart', [videoElementId.toJS], _readNothing);

  Future<CoreJsResult<void>> qrStop() => _call('qrStop', const [], _readNothing);

  /// The dark modules of the QR code for [text], row by row, or a failure when the text does not fit a code.
  CoreJsResult<List<List<bool>>> qrModules(String text) => _callSync('qrModules', [text.toJS], _readQrModules);

  Future<CoreJsResult<Uint8List?>> kvGet(String table, String key) =>
      _call('kvGet', [table.toJS, key.toJS], _readBytesOrNull);

  Future<CoreJsResult<List<String>>> kvKeys(String table, String prefix) =>
      _call('kvKeys', [table.toJS, prefix.toJS], _readStringList);

  Future<CoreJsResult<void>> kvWrite(String table, String batchJson) =>
      _call('kvWrite', [table.toJS, batchJson.toJS], _readNothing);

  /// Closes the session now: the data key is dropped and [handle] fails afterwards.
  Future<CoreJsResult<void>> vaultLock(String handle) => _call('vaultLock', [handle.toJS], _readNothing);

  /// The plain meta entry [name] (`schema`, `snapshot` or `replaced`), or a null value when there is none.
  Future<CoreJsResult<Uint8List?>> metaGet(String name) => _call('metaGet', [name.toJS], _readBytesOrNull);

  Future<CoreJsResult<bool>> metaHasData() => _call('metaHasData', const [], _readBool);

  Future<CoreJsResult<void>> metaMarkReplaced() => _call('metaMarkReplaced', const [], _readNothing);

  Future<CoreJsResult<String>> metaCaptureSnapshot(List<String> keys) =>
      _call('metaCaptureSnapshot', [jsonEncode(keys).toJS], _readString);

  Future<CoreJsResult<String>> metaOpenSnapshot(String ciphertext) =>
      _call('metaOpenSnapshot', [ciphertext.toJS], _readString);

  Future<CoreJsResult<void>> metaRestoreSnapshot(String ciphertext, List<String> added, Uint8List schema) =>
      _call('metaRestoreSnapshot', [ciphertext.toJS, jsonEncode(added).toJS, schema.toJS], _readNothing);

  /// Replaces the old-ciphertext snapshot. With no room the old one stays and the code is `storageQuota`.
  Future<CoreJsResult<void>> metaPutSnapshot(Uint8List bytes) => _call('metaPutSnapshot', [bytes.toJS], _readNothing);

  Future<CoreJsResult<void>> metaDeleteSnapshot() => _call('metaDeleteSnapshot', const [], _readNothing);

  /// Applies [opsJson] (a JSON array of ops) and sets `meta:schema` to [schema] in one transaction.
  Future<CoreJsResult<void>> metaMigrate(String opsJson, Uint8List schema) =>
      _call('metaMigrate', [opsJson.toJS, schema.toJS], _readNothing);

  /// The vault's status, or a null value when there is no vault.
  Future<CoreJsResult<CoreJsVaultStatus?>> vaultStatus() => _call('vaultStatus', const [], _readVaultStatus);

  /// Creates a PIN vault and stores [initialOpsJson] (a JSON array of ops) with it. The value is the session handle.
  Future<CoreJsResult<String>> vaultCreateWithPin(String pin, String initialOpsJson, {Uint8List? schema}) =>
      _call('vaultCreate', [_pinChoice(pin).toJS, initialOpsJson.toJS, if (schema != null) schema.toJS], _readString);

  /// Opens the PIN vault. The value is the session handle.
  Future<CoreJsResult<String>> vaultUnlockWithPin(String pin) =>
      _call('vaultUnlock', [_pinChoice(pin).toJS], _readString);

  /// Checks [pin] against the vault without opening a session.
  Future<CoreJsResult<void>> vaultVerifyWithPin(String pin) =>
      _call('vaultVerify', [_pinChoice(pin).toJS], _readNothing);

  /// Deletes the vault, its keys and the session.
  Future<CoreJsResult<void>> vaultWipe() => _call('vaultWipe', const [], _readNothing);

  Future<CoreJsResult<String>> signEvent(String unsignedJson) => _call('signEvent', [unsignedJson.toJS], _readString);

  Future<CoreJsResult<bool>> verifyRelayEvent(String eventJson, String pubkey, int kind) =>
      _call('verifyRelayEvent', [eventJson.toJS, pubkey.toJS, kind.toJS], _readBool);

  Future<CoreJsResult<String>> signRelayList(int kind, List<List<String>> tags, int createdAtS) =>
      _call('signRelayList', [kind.toJS, jsonEncode(tags).toJS, createdAtS.toJS], _readString);

  Future<CoreJsResult<String>> wrapWelcome(String rumorJson, String recipientHex) =>
      _call('wrapWelcome', [rumorJson.toJS, recipientHex.toJS], _readString);

  Future<CoreJsResult<String>> wrapGroupRecovery(String rumorJson, String recipientHex) =>
      _call('wrapGroupRecovery', [rumorJson.toJS, recipientHex.toJS], _readString);

  Future<CoreJsResult<String>> unwrapGift(String eventJson) => _call('unwrapGift', [eventJson.toJS], _readString);

  /// Verifies the author, kind, NIP-01 hash and signature of [eventJson].
  Future<CoreJsResult<bool>> verifyNostrEvent(String eventJson, String expectedPubkey, int expectedKind) =>
      _call('verifyNostrEvent', [eventJson.toJS, expectedPubkey.toJS, expectedKind.toJS], _readBool);

  Future<CoreJsResult<R>> _call<R>(
    String name,
    List<JSAny?> args,
    CoreJsResult<R> Function(JSObject envelope) read,
  ) async {
    try {
      final raw = _api.callMethodVarArgs<JSAny?>(name.toJS, args);
      final settled = raw.isA<JSPromise>() ? await (raw as JSPromise).toDart : raw;
      return switch (_envelopeOf(settled)) {
        CoreJsOk(:final value) => read(value),
        CoreJsFailure(:final code) => CoreJsFailure(code),
      };
    } catch (_) {
      return const CoreJsFailure(CoreJsErrorCode.loadFailed);
    }
  }

  CoreJsResult<R> _callSync<R>(String name, List<JSAny?> args, CoreJsResult<R> Function(JSObject envelope) read) {
    try {
      return switch (_envelopeOf(_api.callMethodVarArgs<JSAny?>(name.toJS, args))) {
        CoreJsOk(:final value) => read(value),
        CoreJsFailure(:final code) => CoreJsFailure(code),
      };
    } catch (_) {
      return const CoreJsFailure(CoreJsErrorCode.loadFailed);
    }
  }
}

String _pinChoice(String pin) => jsonEncode(<String, Object?>{'kind': 'pin', 'pin': pin});

CoreJsResult<CoreJsVaultStatus?> _readVaultStatus(JSObject envelope) {
  if (!envelope.hasProperty('value'.toJS).toDart) {
    return const CoreJsFailure(CoreJsErrorCode.loadFailed);
  }
  final value = envelope.getProperty<JSAny?>('value'.toJS);
  if (value == null) return const CoreJsOk<CoreJsVaultStatus?>(null);
  if (!value.isA<JSString>()) {
    return const CoreJsFailure(CoreJsErrorCode.loadFailed);
  }
  try {
    final map = jsonDecode((value as JSString).toDart) as Map<String, Object?>;
    final choice = map['choice']! as Map<String, Object?>;
    final waitUntil = map['waitUntil']! as num;
    return CoreJsOk(CoreJsVaultStatus(kind: choice['kind']! as String, waitUntilMs: waitUntil.toInt()));
  } catch (_) {
    return const CoreJsFailure(CoreJsErrorCode.loadFailed);
  }
}

CoreJsResult<CoreJsIdentity> _identity(String json) {
  try {
    final map = jsonDecode(json) as Map<String, Object?>;
    return CoreJsOk(CoreJsIdentity(handle: map['handle']! as String, pubkey: map['pubkey']! as String));
  } catch (_) {
    return const CoreJsFailure(CoreJsErrorCode.loadFailed);
  }
}

/// One answered envelope: an object whose `ok` is a boolean, or a failure. A success keeps the
/// envelope object so the caller can read `value` in the shape it expects; a failure carries
/// only its code. Type checks use `isA`, never `is`: on dart2wasm the representation of every JS
/// primitive type is the same, so `is` answers the wrong question there.
CoreJsResult<JSObject> _envelopeOf(JSAny? raw) {
  if (raw == null || !raw.isA<JSObject>()) {
    return const CoreJsFailure(CoreJsErrorCode.loadFailed);
  }
  final envelope = raw as JSObject;
  final okFlag = envelope.getProperty<JSAny?>('ok'.toJS);
  if (!okFlag.isA<JSBoolean>()) {
    return const CoreJsFailure(CoreJsErrorCode.loadFailed);
  }
  if ((okFlag as JSBoolean).toDart) return CoreJsOk(envelope);
  final code = envelope.getProperty<JSAny?>('code'.toJS);
  return CoreJsFailure(CoreJsErrorCode.parse(code.isA<JSString>() ? (code as JSString).toDart : null));
}

// Every reader converts the success value inside the call's try, so a value of the wrong
// shape can only ever come out as a failure envelope, never as an exception.

CoreJsResult<String> _readString(JSObject envelope) {
  final value = envelope.getProperty<JSAny?>('value'.toJS);
  if (!value.isA<JSString>()) {
    return const CoreJsFailure(CoreJsErrorCode.loadFailed);
  }
  return CoreJsOk((value as JSString).toDart);
}

CoreJsResult<bool> _readBool(JSObject envelope) {
  final value = envelope.getProperty<JSAny?>('value'.toJS);
  if (!value.isA<JSBoolean>()) {
    return const CoreJsFailure(CoreJsErrorCode.loadFailed);
  }
  return CoreJsOk((value as JSBoolean).toDart);
}

CoreJsResult<void Function()> _readStopFunction(JSObject envelope) {
  final value = envelope.getProperty<JSAny?>('value'.toJS);
  if (!value.isA<JSFunction>()) {
    return const CoreJsFailure(CoreJsErrorCode.loadFailed);
  }
  final stop = value as JSFunction;
  return CoreJsOk(() {
    try {
      stop.callAsFunction();
    } catch (_) {}
  });
}

CoreJsResult<Uint8List?> _readBytesOrNull(JSObject envelope) {
  if (!envelope.hasProperty('value'.toJS).toDart) {
    return const CoreJsFailure(CoreJsErrorCode.loadFailed);
  }
  final value = envelope.getProperty<JSAny?>('value'.toJS);
  if (value == null) return const CoreJsOk<Uint8List?>(null);
  if (!value.isA<JSUint8Array>()) {
    return const CoreJsFailure(CoreJsErrorCode.loadFailed);
  }
  return CoreJsOk((value as JSUint8Array).toDart);
}

CoreJsResult<List<List<bool>>> _readQrModules(JSObject envelope) {
  final value = envelope.getProperty<JSAny?>('value'.toJS);
  if (!value.isA<JSString>()) {
    return const CoreJsFailure(CoreJsErrorCode.loadFailed);
  }
  try {
    final map = jsonDecode((value as JSString).toDart) as Map<String, Object?>;
    final size = map['size']! as int;
    final rows = (map['rows']! as List<Object?>).cast<String>();
    if (rows.length != size || rows.any((row) => row.length != size)) {
      return const CoreJsFailure(CoreJsErrorCode.loadFailed);
    }
    return CoreJsOk([
      for (final row in rows) [for (var i = 0; i < size; i++) row.codeUnitAt(i) == 0x31],
    ]);
  } catch (_) {
    return const CoreJsFailure(CoreJsErrorCode.loadFailed);
  }
}

CoreJsResult<List<String>> _readStringList(JSObject envelope) {
  final value = envelope.getProperty<JSAny?>('value'.toJS);
  if (!value.isA<JSString>()) {
    return const CoreJsFailure(CoreJsErrorCode.loadFailed);
  }
  try {
    final decoded = jsonDecode((value as JSString).toDart);
    if (decoded is! List<Object?>) {
      return const CoreJsFailure(CoreJsErrorCode.loadFailed);
    }
    final result = <String>[];
    for (final item in decoded) {
      if (item is! String) {
        return const CoreJsFailure(CoreJsErrorCode.loadFailed);
      }
      result.add(item);
    }
    return CoreJsOk(result);
  } catch (_) {
    return const CoreJsFailure(CoreJsErrorCode.loadFailed);
  }
}

/// For entries whose success value is null: anything (or nothing) in `value` is accepted.
CoreJsResult<void> _readNothing(JSObject envelope) => const CoreJsOk<void>(null);
