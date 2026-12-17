import 'dart:convert';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:typed_data';

import 'package:ilchon_core/ilchon_core.dart';
import 'package:ilchon_marmot_host/ilchon_marmot_host.dart';
import 'package:ilchon_mdk_web/ilchon_mdk_web.dart';
import 'package:web/web.dart' as web;

import 'core_js/core_js_bindings.dart';
import 'locks_web.dart';
import 'mdk_support_log.dart';
import 'session_messaging.dart';
import 'session_web_port.dart';
import 'signer_web.dart';

const _moduleFile = String.fromEnvironment('ILCHON_MDK_JS', defaultValue: 'ilchon_mdk_wasm.js');
const _wasmFile = String.fromEnvironment('ILCHON_MDK_WASM', defaultValue: 'ilchon_mdk_wasm_bg.wasm');
const _testRelays = String.fromEnvironment('ILCHON_TEST_RELAYS');

// Default Marmot message relays (distinct operators) and lookup relay.
const _writeRelays = [
  'wss://relay.coinos.io',
  'wss://nostr.mom',
  'wss://nostr.self-determined.de',
  'wss://relay.us.whitenoise.chat',
];
const _lookupRelays = ['wss://purplepag.es'];

/// Keep existing rooms on their original storage format, including across a downgrade.
bool useDirectSession(List<String> keys, {required bool available}) {
  final session = keys.any((key) => key.startsWith('mdk/session/'));
  final legacy = keys.any((key) => key != 'mdk/wtoken' && !key.startsWith('mdk/session/'));
  if (session && (legacy || !available)) throw const VaultException(VaultFailure.storageFormat);
  return available && !legacy;
}

/// The deploy transport factory for the tab that owns the profile lock.
final class WebDeployNetwork implements FacadeFactory {
  WebDeployNetwork({
    required Uri assets,
    required this._lock,
    required this._signer,
    required this._clock,
    required this._entropy,
    this._supportLog,
  }) : _facade = WebFacadeFactory(module: assets.resolve(_moduleFile), wasm: assets.resolve(_wasmFile));

  final WebProfileLock _lock;
  final SignerWeb _signer;
  final Clock _clock;
  final Entropy _entropy;
  final WebFacadeFactory _facade;
  final MdkSupportLog? _supportLog;
  Future<void>? _ready;
  _ProfileLifecycle? _lifecycle;
  bool _direct = false;

  /// Downloads both assets and prepares the wasm facade before the first network start.
  Future<void> prepare() => _ready ??= _prepare().onError((Object error, StackTrace stack) {
    _supportLog?.diagnostic(HostDiagnostic.loadFailed);
    Error.throwWithStackTrace(error, stack);
  });

  Future<void> _prepare() async {
    final module = await importModule(_facade.module.toString().toJS).toDart;
    if (module.getProperty<JSAny?>('BrowserSession'.toJS) == null) {
      await _facade.prepare();
      return;
    }
    final exports = await _facade.loadModule();
    final browser = exports.getProperty<JSObject>('BrowserSession'.toJS);
    if (browser.callMethod<JSNumber>('apiVersion'.toJS).toDartInt != 1) {
      throw StateError('MDK_SESSION_API_MISMATCH');
    }
    _direct = true;
  }

  /// Choose only after unlocking. Never retry a failed open with a different engine.
  Future<MessagingNetwork> openForIdentity(PeerId peer, VaultSession? Function() session) async {
    await prepare();
    if (!_lock.lockHeld) throw const StorageException(StorageFailure.locked);
    final kv = session()?.kv ?? (throw const StorageException(StorageFailure.locked));
    final keys = await kv.keys(prefix: 'mdk/');
    if (!useDirectSession(keys, available: _direct)) return networkForIdentity(peer, session);
    final testRelays = _testRelays.isEmpty ? null : _testRelays.split(',');
    final port = WebSessionMessagingPort(
      peer: peer,
      load: _facade.loadModule,
      lock: _lock,
      vault: () => _lock.lockHeld ? session() : null,
      signer: _signer,
      clock: _clock,
      entropy: _entropy,
      lifecycle: _lifecycle ??= _ProfileLifecycle(_lock),
      writeRelays: testRelays ?? _writeRelays,
      lookupRelays: testRelays ?? _lookupRelays,
      testRelays: testRelays != null,
      resetChannels: testRelays != null && const bool.fromEnvironment('ILCHON_TEST_RESET_CHANNELS'),
      diagnose: _supportLog?.diagnostic,
    );
    final probe = port.storageConformance;
    final network = SessionMessaging(port, _clock, probe?.consumer);
    probe?.install(
      network: network,
      readEvidence: port.storageConformanceEvidence,
      releaseOwnedLockWhenCached: _lock.releaseWhenCachedForConformance,
    );
    return network;
  }

  @override
  Future<FacadeEngine> create() async {
    await prepare();
    return _facade.create();
  }

  /// Uses the active vault session for storage and signing without exporting its handle or account secret.
  MarmotNetwork networkForIdentity(PeerId peer, VaultSession? Function() session) {
    VaultSession? unlockedSession() => _lock.lockHeld ? session() : null;
    final testRelays = _testRelays.isEmpty ? null : _testRelays.split(',');

    return MarmotNetwork(
      factory: this,
      relays: WebRelayPool(),
      store: _SessionKv(unlockedSession),
      clock: _clock,
      entropy: _entropy,
      identity: _VaultIdentity(peer.hex, _signer, unlockedSession),
      codec: const WebStateCodec(),
      digest: const WebHostDigest(),
      profileLock: _lock,
      lifecycle: _lifecycle ??= _ProfileLifecycle(_lock),
      observer: _supportLog,
      writeRelays: testRelays ?? _writeRelays,
      lookupRelays: testRelays ?? _lookupRelays,
      verifyEvent: (event, {required expectedPubkey, required expectedKind}) async =>
          switch (await _signer.verifyNostrEvent(jsonEncode(event.fields), expectedPubkey, expectedKind)) {
            CoreJsOk(:final value) => value,
            CoreJsFailure() => false,
          },
      resetChannelsOnStart: testRelays != null && const bool.fromEnvironment('ILCHON_TEST_RESET_CHANNELS'),
    );
  }

  /// Detaches lifecycle listeners when the composition is torn down.
  Future<void> dispose() async => _lifecycle?.web.dispose();
}

final class _SessionKv implements SecureKv {
  const _SessionKv(this._session);

  final VaultSession? Function() _session;

  SecureKv get _kv => _session()?.kv ?? (throw const StorageException(StorageFailure.locked));

  @override
  Future<Uint8List?> get(String key) async => _kv.get(key);

  @override
  Future<List<String>> keys({String prefix = ''}) async => _kv.keys(prefix: prefix);

  @override
  Future<void> write(List<KvOp> ops, {Uint8List? expect}) async => _kv.write(ops, expect: expect);
}

final class _VaultIdentity implements HostIdentity {
  const _VaultIdentity(this.pubkey, this._signer, this._session);

  @override
  final String pubkey;
  final SignerWeb _signer;
  final VaultSession? Function() _session;

  @override
  bool get unlocked => _session() != null;

  @override
  Future<void> waitUntilUnlocked() async {
    // RealCore starts the network after opening the vault. A missing session here means access was lost.
    if (!unlocked) throw const StorageException(StorageFailure.locked);
  }

  @override
  Future<List<JsonMap>> sign(List<SignRequest> requests) async {
    final results = <JsonMap>[];
    for (final request in requests) {
      if (!unlocked) break;
      final fields = request.fields;
      final unsigned = fields['unsigned']! as JsonMap;
      final wrap = fields['purpose'] == 'welcome_wrap';
      final result = await (wrap
          ? _signer.wrapWelcome(jsonEncode(unsigned), fields['recipient']! as String)
          : _signer.signEvent(jsonEncode(unsigned)));
      if (result is! CoreJsOk<String>) throw const StorageException(StorageFailure.unavailable);
      if (_testRelays.isNotEmpty && unsigned['kind'] == 450) {
        web.console.info('ILCHON_TEST_MDK_SIGNED_450'.toJS);
      }
      results.add({
        'request_id': fields['request_id'],
        if (wrap) 'wrap': jsonDecode(result.value) else 'sig': result.value,
      });
    }
    return results;
  }

  @override
  Future<JsonMap?> unwrap(NostrEvent wrap) async {
    if (!unlocked) return null;
    return switch (await _signer.unwrapGift(jsonEncode(wrap.fields))) {
      CoreJsOk(:final value) => {
        'rumor': jsonDecode(value.rumorJson),
        'seal_pubkey': value.sealPubkey,
        'wrap_id': value.wrapId,
      },
      CoreJsFailure() => null,
    };
  }
}

final class _ProfileLifecycle implements HostLifecycle {
  _ProfileLifecycle(this._lock);

  final WebProfileLock _lock;
  final web = WebHostLifecycle();

  @override
  Stream<LifecycleSignal> get signals => web.signals;

  @override
  void reload() => _lock.reloadOnce();
}
