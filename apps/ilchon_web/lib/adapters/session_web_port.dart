import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:ilchon_core/ilchon_core.dart';
import 'package:ilchon_marmot_host/ilchon_marmot_host.dart';
import 'package:ilchon_mdk_web/ilchon_mdk_web.dart';
import 'package:web/web.dart' as web;

import 'core_js/core_js_bindings.dart';
import 'locks_web.dart';
import 'session_conformance_error.dart';
import 'session_crash_probe.dart';
import 'session_image.dart';
import 'session_messaging.dart';
import 'session_relay_transport.dart';
import 'session_storage_conformance.dart';
import 'session_wake_timer.dart';
import 'signer_web.dart';

const _conformance = bool.fromEnvironment('ILCHON_MDK_CONFORMANCE');
const _orphanKey = 'mdk/session/image.orphan';
const _unreadableKey = 'mdk/session/unreadable';
const _listKey = 'mdk/session/relay-lists';
const _recentGroupEventLimit = 512;
const _retainedCommitRecheck = Duration(hours: 1);

@JS('Promise.reject')
external JSPromise<_BrowserSession> _rejectBrowserOpen(JSAny? reason);

extension type _SessionClass(JSObject _) implements JSObject {
  external JSPromise<_BrowserSession> open(JSString input, JSFunction host);
}

extension type _BrowserSession(JSObject _) implements JSObject {
  external JSPromise<JSString> call(JSString method, JSString input);
  external void free();
}

/// Owns the Wasm instance, exclusive vault writes, and ordered browser callbacks for one profile.
final class WebSessionMessagingPort implements SessionMessagingPort {
  WebSessionMessagingPort({
    required this.peer,
    required this.load,
    required this.lock,
    required this.vault,
    required this.signer,
    required this.clock,
    required this.entropy,
    required this.lifecycle,
    required List<String> writeRelays,
    required List<String> lookupRelays,
    this.testRelays = false,
    this.resetChannels = false,
    this.diagnose,
  }) : writeRelays = List.unmodifiable(writeRelays),
       lookupRelays = List.unmodifiable(lookupRelays);

  final PeerId peer;
  final Future<JSObject> Function() load;
  final WebProfileLock lock;
  final VaultSession? Function() vault;
  final SignerWeb signer;
  final Clock clock;
  final Entropy entropy;
  final HostLifecycle lifecycle;
  final List<String> writeRelays;
  final List<String> lookupRelays;
  final bool testRelays;
  final bool resetChannels;
  final void Function(HostDiagnostic)? diagnose;

  late final SessionStorageConformance? storageConformance = SessionStorageConformance.enabled && testRelays
      ? SessionStorageConformance()
      : null;

  final _events = StreamController<JsonMap>.broadcast(sync: true);
  final _codec = const WebStateCodec();
  final _pendingInputs = <(String, String), NostrEvent>{};
  final _recentGroupEvents = <String>{};
  final _knownRooms = <JsonMap>[];
  final _unreadableRooms = <String>{};
  final _commitRecheckAt = <String, int>{};
  bool _commitQueryRunning = false;
  Future<void> _queue = Future.value();
  Future<void> _writes = Future.value();
  _BrowserSession? _browser;
  SessionRelayTransport? _relay;
  StreamSubscription<LifecycleSignal>? _life;
  final _wakeTimer = SessionWakeTimer();
  late final _images = SessionImageStore(
    store: () => _store,
    verifyHeld: lock.verifyHeld,
    compress: _codec.compress,
    entropy: entropy,
    beforeImageWrite: _conformance ? markSessionImageWriteForCrashProbe : null,
  );
  String? _slot;
  String? _inviteRef;
  int? _inviteCreatedAt;
  NetFailure? _storageFailure;
  bool _sendQuotaPending = false;
  bool _imageQuotaFailed = false;
  bool _started = false;
  late bool _channelResetPending = resetChannels && testRelays;
  bool _closing = false;
  bool _wakeQueued = false;
  bool _wakeAgain = false;
  bool _wakeOnSocket = false;
  bool _wakeForSend = false;
  bool _foregroundResume = false;
  bool _ingestQueued = false;
  int _foregroundSends = 0;
  String? _messageType;
  final _conformanceSends = _conformance ? <String, int>{} : null;
  int _conformanceInviteRefChanges = 0;
  final _conformanceFixtureRooms = _conformance ? <String>{} : null;
  final _conformanceErrors = _conformance ? <String>[] : null;

  @override
  Stream<JsonMap> get events => _events.stream;

  SecureKv get _store => (lock.lockHeld ? vault() : null)?.kv ?? (throw const StorageException(StorageFailure.locked));
  int get _nowS => clock.now().epochMs ~/ 1000;

  Future<T> _serial<T>(Future<T> Function() work) {
    final next = _queue.then((_) => work());
    _queue = next.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return next;
  }

  @override
  Future<Object?> call(String method, JsonMap input) {
    final foregroundSend = method == 'send';
    if (foregroundSend) {
      _foregroundSends++;
      _relay?.yieldSecondaryPublishes();
    }
    if (method == 'stop') {
      _closing = true;
      _wakeTimer.cancel();
      _relay?.interruptPublishes();
    }
    return _serial(() async {
      try {
        return await _dispatch(method, input);
      } on StorageException catch (error) {
        throw SessionMessagingFailure(storageNetFailure(error.failure));
      } finally {
        if (foregroundSend) _foregroundSends--;
      }
    });
  }

  Future<Object?> _dispatch(String method, JsonMap input) async {
    switch (method) {
      case 'start':
        if (_started && !_closing) return null;
        _closing = false;
        await _open();
        try {
          if (_channelResetPending) {
            _channelResetPending = false;
            for (final row in (await _raw('groups', const {}) as List).cast<JsonMap>()) {
              await _raw('forget', {'group': row['id']});
            }
          }
          await _raw('start', input);
          _started = true;
          _life = lifecycle.signals.listen(_onLife);
          if (_conformance && testRelays) {
            final restoredFixture = web.window.getProperty<JSAny?>('__ilchonConformanceFixtureRoom'.toJS);
            if (restoredFixture.isA<JSString>()) {
              _conformanceFixtureRooms!.add((restoredFixture as JSString).toDart);
            }
          }
          await _refreshRooms();
          if (_conformance && testRelays) _installConformanceBridge();
          if (testRelays) web.console.info('ILCHON_TEST_MDK_SESSION'.toJS);
          _wake();
          return null;
        } on Object {
          await _stop();
          rethrow;
        }
      case 'stop':
        await _stop();
        return null;
      case 'pending':
        if (_started) return _raw(method, input);
        try {
          if (_browser == null && await _store.get(SessionImageStore.imageKey) == null) {
            return const <String>[];
          }
          await _open();
        } on StorageException catch (error) {
          throw sessionOpenFailure(error);
        }
        return _raw(method, input);
      case _ when !_started || _closing:
        throw const SessionMessagingFailure(NetFailure.offline);
      case 'open_room':
        final result = await _openRoom(input);
        await _refreshRooms();
        return result;
      case 'identity_used_elsewhere':
        return _identityUsedElsewhere(input['since_ms']! as int);
      case 'key_package':
        await _ensureLists();
        return _ensureKeyPackage();
      case 'groups':
        return _refreshRooms();
      case 'send' || 'retry_parked' when _unreadableRooms.contains(input['group']):
        throw const SessionMessagingFailure(NetFailure.roomUnreadable);
      case 'send':
        return _send(input);
      default:
        final result = await _raw(method, input);
        if (const {'accept', 'forget', 'retry_parked'}.contains(method)) {
          await _refreshRooms();
        }
        return result;
    }
  }

  Future<Object?> _send(JsonMap input) async {
    if (_conformance && testRelays) {
      final type = (jsonDecode(input['text']! as String) as JsonMap)['t'] as String?;
      if (type != null) {
        _conformanceSends!.update(type, (count) => count + 1, ifAbsent: () => 1);
      }
    }
    if (_sendQuotaPending) await _restoreAfterSendQuota();
    if (_storageFailure case final failure?) {
      throw SessionMessagingFailure(failure);
    }
    if (testRelays) {
      _messageType = (jsonDecode(input['text']! as String) as JsonMap)['t'] as String?;
    }
    final Object? receipt;
    try {
      receipt = await _raw('send', input);
    } on Object {
      _sendQuotaPending = _storageFailure == NetFailure.storageFull;
      rethrow;
    } finally {
      _messageType = null;
    }
    await _refreshRooms();
    _wake(immediate: true, foreground: true);
    return receipt;
  }

  Future<void> _restoreAfterSendQuota() async {
    // The failed send left the Wasm image ahead of the vault. Reopen the last
    // committed image when the caller makes a new send, without replaying the failed command.
    _browser?.free();
    _browser = null;
    try {
      final previousToken = _images.token;
      if (previousToken == null || !await lock.verifyHeld()) {
        throw const StorageException(StorageFailure.reloadRequired);
      }
      final store = _store;
      final stored = await _openStoredImage(store, (saved) async {
        if (!listEquals(previousToken, await store.get(wtokenKey))) {
          throw const StorageException(StorageFailure.reloadRequired);
        }
        if (saved == null) throw const StorageException(StorageFailure.damaged);
        _storageFailure = null;
      });
      await _retainHydrationQuarantine(stored);
      // The initial startup has already applied recalls. This start restores
      // subscriptions and checks the existing write token before enabling them.
      await _raw('start', const {'recall_peers': <String>[], 'recall_rooms': <String>[]});
      _sendQuotaPending = false;
      _background(_drainInputs);
    } on Object catch (error) {
      _browser?.free();
      _browser = null;
      final failure = switch (error) {
        StorageException(failure: final reason) => storageNetFailure(reason),
        SessionMessagingFailure(:final failure) => failure,
        _ => _storageFailure ?? NetFailure.storageCorrupt,
      };
      _storageFailure = failure;
      _sendQuotaPending = failure == NetFailure.storageFull || failure == NetFailure.storageUnavailable;
      if (failure == NetFailure.reloadRequired) lifecycle.reload();
      throw SessionMessagingFailure(failure);
    }
  }

  Future<void> _open() async {
    if (_browser != null) return;
    if (!lock.supported) {
      throw const SessionOpenFailure(NetFailure.lockUnsupported);
    }
    if (!await lock.verifyHeld()) {
      throw const SessionOpenFailure(NetFailure.profileOpenElsewhere);
    }
    _storageFailure = null;
    final store = _store;
    _images.token = await store.get(wtokenKey);
    final savedSlot = await store.get(SessionImageStore.slotKey);
    final relay = _relay = SessionRelayTransport(
      pool: WebRelayPool(),
      writeRelays: writeRelays,
      lookupRelays: lookupRelays,
      nowSeconds: () => _nowS,
      historyLimit: SessionRelayTransport.configuredHistoryLimit(
        testRelays: testRelays,
        useProductionHistoryLimit: storageConformance?.useProductionHistoryLimit ?? false,
      ),
      onMessage: _queueInput,
      beginHistory: _beginHistory,
      endHistory: _endHistory,
      onGroupHistory: (group) => _background(() async {
        if (!_started || _closing) return;
        await _drainInputs();
        await _raw('eose', {'group': group});
        await _refreshRooms();
      }),
      onConnection: (reopened) {
        _emitRooms();
        _emitStatus();
        if (reopened) _wake(reopened: true);
      },
    );
    try {
      final saved = await _openStoredImage(store, (saved) => _prepareImage(store, savedSlot, saved));
      await _retainHydrationQuarantine(saved);
      await relay.connectConfigured();
    } on Object catch (error) {
      _browser?.free();
      _browser = null;
      await relay.close();
      _relay = null;
      throw sessionOpenFailure(error, hostFailure: _storageFailure);
    }
  }

  Future<void> _retainHydrationQuarantine(Uint8List? original) async {
    final groups = (await _raw('groups', const {}) as List<Object?>).cast<JsonMap>();
    final reported = {
      for (final group in groups)
        if (group['hydration_quarantined'] == true) group['id']! as String,
    };
    final injected = storageConformance?.takeHydrationReport();
    if (injected != null && groups.any((group) => group['id'] == injected)) {
      reported.add(injected);
    }
    if (reported.difference(_unreadableRooms).isEmpty) return;
    if (original == null) throw const StorageException(StorageFailure.damaged);
    final unreadable = {..._unreadableRooms, ...reported}.toList()..sort();
    // Open can repair the in-memory image. Preserve its original encrypted-store
    // record before start is allowed to write the repaired image.
    await _save(
      () async => [
        if (await _store.get(_orphanKey) == null) Put(_orphanKey, original),
        Put(_unreadableKey, Uint8List.fromList(utf8.encode(jsonEncode(unreadable)))),
      ],
    );
    _unreadableRooms.addAll(reported);
    if (storageConformance case final probe?) {
      probe.hydrationSource = await SessionStorageConformance.digest(original);
    }
    diagnose?.call(HostDiagnostic.orphanPending);
    if (storageConformance != null) {
      web.console.info(HostDiagnostic.orphanPending.code.toJS);
    }
  }

  Future<void> _prepareImage(SecureKv store, Uint8List? savedSlot, Uint8List? saved) async {
    if (storageConformance case final probe?) {
      probe.startupImage = saved == null ? null : await SessionStorageConformance.digest(saved);
    }
    try {
      final slot = savedSlot == null ? _hex(entropy.bytes(32)) : utf8.decode(savedSlot);
      if (!RegExp(r'^[0-9a-f]{64}$').hasMatch(slot) || (saved != null && savedSlot == null)) {
        throw const FormatException('invalid_session_slot');
      }
      _slot = slot;
      final marks = await store.get(_unreadableKey);
      final unreadable = marks == null ? const <Object?>[] : jsonDecode(utf8.decode(marks));
      final groupId = RegExp(r'^(?:[0-9a-f]{2})+$');
      if (unreadable is! List || !unreadable.every((value) => value is String && groupId.hasMatch(value))) {
        throw const FormatException('invalid_session_unreadable');
      }
      _unreadableRooms
        ..clear()
        ..addAll(unreadable.cast<String>());
    } on FormatException {
      diagnose?.call(HostDiagnostic.stateCorrupt);
      throw const StorageException(StorageFailure.damaged);
    }
  }

  Future<Uint8List?> _openStoredImage(SecureKv store, Future<void> Function(Uint8List?) prepare) async {
    try {
      return await openSessionImage(store: store, prepare: prepare, decompress: _codec.decompress, open: _openBrowser);
    } on SessionMessagingFailure catch (error) {
      final failure = sessionOpenFailure(error, hostFailure: _storageFailure);
      if (failure.failure == NetFailure.storageCorrupt) diagnose?.call(HostDiagnostic.stateCorrupt);
      throw failure;
    }
  }

  Future<void> _openBrowser(Uint8List? image, void Function(String) rejected) async {
    storageConformance?.onBrowserOpen();
    final entry = (await load()).getProperty<JSObject>('BrowserSession'.toJS);
    final open = jsonEncode({
      'account': peer.hex,
      'slot': _slot!,
      'origin_relays': writeRelays,
      'reclaim_on_image_limit': true,
      if (image != null) 'image': base64Encode(image),
    });
    JSPromise<JSString> invokeHost(JSString operation, JSString input) =>
        _host(operation.toDart, input.toDart).then((contents) => contents.toJS).toJS;
    final opening = _SessionClass(entry).open(open.toJS, invokeHost.toJS);
    JSPromise<_BrowserSession> captureFailure(JSAny? reason) {
      if (reason.isA<JSString>()) rejected((reason as JSString).toDart);
      return _rejectBrowserOpen(reason);
    }

    _browser = await opening.callMethod<JSPromise<_BrowserSession>>('catch'.toJS, captureFailure.toJS).toDart;
  }

  Future<void> _stop() async {
    _started = false;
    _wakeTimer.cancel();
    await _life?.cancel();
    _life = null;
    _pendingInputs.clear();
    _recentGroupEvents.clear();
    _commitRecheckAt.clear();
    _commitQueryRunning = false;
    _knownRooms.clear();
    _unreadableRooms.clear();
    try {
      if (_browser != null && _storageFailure == null && lock.lockHeld) {
        await _raw('stop', const {});
      }
    } finally {
      _browser?.free();
      _browser = null;
      await _relay?.close();
      _relay = null;
      _inviteRef = null;
      _inviteCreatedAt = null;
      _wakeAgain = false;
      _wakeOnSocket = false;
      _wakeForSend = false;
      _foregroundResume = false;
      _listAcks.clear();
      _sendQuotaPending = false;
    }
  }

  void _installConformanceBridge() {
    JSPromise<JSString> invoke(JSString name, JSString input) {
      return _serial(() async {
        final method = name.toDart;
        if (!method.startsWith('conformance_')) {
          throw ArgumentError('Unsupported conformance operation');
        }
        if (!_started || _closing) {
          throw const SessionMessagingFailure(NetFailure.offline);
        }
        final arg = jsonDecode(input.toDart) as JsonMap;
        final result = switch (method) {
          'conformance_projected_groups' => _projectedRooms(),
          'conformance_room_routes' => _roomRoutes(arg['group']! as String),
          'conformance_session_groups' => await _raw('groups', const {}),
          'conformance_ingest_and_accept' => await _conformanceIngestAndAccept(arg),
          'conformance_app_send_count' => _conformanceSends?[arg['type']] ?? 0,
          'conformance_ensure_key_package' => await _dispatch('key_package', const {}),
          'conformance_invite_ref_changes' => _conformanceInviteRefChanges,
          'conformance_key_test_ingress' => await _conformanceKeyResult('ingest', arg),
          'conformance_key_test_open_room' => await _conformanceKeyResult('open_room', arg),
          _ => await _raw(method, arg),
        };
        if (const {'conformance_keys_create', 'conformance_keys_open', 'conformance_keys_accept'}.contains(method) &&
            result is JsonMap) {
          if (result['group'] case final String group) {
            _conformanceFixtureRooms!.add(group);
          }
        }
        return jsonEncode(
          method == 'conformance_observe' && result is JsonMap ? {...result, 'errors': _conformanceErrors} : result,
        ).toJS;
      }).onError<Object>((error, stack) {
        final details = describeConformanceError(error, stack);
        final constructor = globalContext['Error'] as JSFunction;
        final rejection = constructor.callAsConstructor<JSObject>(details.message.toJS);
        rejection['stack'] = details.stack.toJS;
        // Future.toJS passes JavaScript rejection values through unchanged.
        throw rejection;
      }).toJS;
    }

    final key = 'mdkTest'.toJS;
    final bridge = web.window.hasProperty(key).toDart ? web.window.getProperty<JSObject>(key) : JSObject();
    bridge.setProperty('call'.toJS, invoke.toJS);
    web.window.setProperty(key, bridge);
  }

  Future<JsonMap> _conformanceIngestAndAccept(JsonMap input) async {
    final event = input['event'] as JsonMap;
    // Keep background unknown-inviter handling outside this synthetic invite.
    final ingested = await _raw('conformance_keys_ingest', {'event': event}) as JsonMap;
    if (ingested['outcome'] != 'invite') return ingested;
    return await _raw('conformance_keys_accept', {'id': event['id']}) as JsonMap;
  }

  Future<JsonMap> _conformanceKeyResult(String method, JsonMap input) async {
    try {
      return {'result': await _dispatch(method, input)};
    } on SessionMessagingFailure catch (error) {
      return {'failure': error.failure.name};
    }
  }

  Future<Object?> _raw(String method, JsonMap input, {bool exactInviteRef = false}) async {
    final failure = _storageFailure;
    if (failure != null) throw SessionMessagingFailure(failure);
    final browser = _browser;
    if (browser == null) {
      throw const SessionMessagingFailure(NetFailure.offline);
    }
    final response = jsonDecode((await browser.call(method.toJS, jsonEncode(input).toJS).toDart).toDart);
    if (_storageFailure case final failure?) {
      throw SessionMessagingFailure(failure);
    }
    if (response is JsonMap) {
      if (!_closing) {
        _wakeTimer.scheduleQueuedSend(response, () => _wake(immediate: true));
      }
      if (response['error'] case final String code) {
        if (method == 'ingest' && code == 'event') {
          return const {'outcome': 'ignored'};
        }
        if (_conformance && testRelays) _conformanceErrors!.add(code);
        throw SessionMessagingFailure(_mapCode(code, exactInviteRef: exactInviteRef));
      }
      if (response['diagnostics'] case final List<Object?> codes) {
        for (final code in codes) {
          if (code == HostDiagnostic.parkedDropped.code) {
            diagnose?.call(HostDiagnostic.parkedDropped);
          }
          if (code == HostDiagnostic.orphanPending.code) {
            diagnose?.call(HostDiagnostic.orphanPending);
          }
        }
      }
      if (response['events'] case final List<Object?> effects) {
        for (final effect in effects.cast<JsonMap>()) {
          _events.add(effect);
        }
      }
      if (response.containsKey('ref') && response['ref'] != _inviteRef) {
        _inviteRef = response['ref'] as String?;
        _events.add({'type': 'my_invite_ref', 'ref': _inviteRef});
        if (_conformance && testRelays) _conformanceInviteRefChanges++;
      }
      if (response['ref_created_at'] case final int stamp) {
        _inviteCreatedAt = stamp;
      }
    }
    return response;
  }

  Future<String> _host(String operation, String data) async {
    if (_storageFailure != null || !lock.lockHeld || vault() == null) {
      throw const StorageException(StorageFailure.locked);
    }
    final arg = jsonDecode(data);
    if (const bool.fromEnvironment('ILCHON_MDK_CONFORMANCE') && operation == 'conformance_point') {
      return pauseAtSessionCheckpoint((arg as JsonMap)['point']! as String);
    }
    final relay = _relay!;
    switch (operation) {
      case 'persist_or_reclaim':
      case 'persist':
        try {
          final result = await _write((expectation) => _images.persist(operation, arg as String, _slot!, expectation));
          if (result == 'null') _imageQuotaFailed = false;
          return result;
        } on StorageException catch (error) {
          if (error.failure == StorageFailure.quota) {
            if (_imageQuotaFailed) diagnose?.call(HostDiagnostic.storageFull);
            _imageQuotaFailed = true;
          }
          rethrow;
        }
      case 'sign':
        final signature = _signed(await signer.signEvent(data));
        if (testRelays && (arg as JsonMap)['kind'] == 450) {
          web.console.info('ILCHON_TEST_MDK_SIGNED_450'.toJS);
        }
        return jsonEncode(signature);
      case 'wrap' || 'wrap_group_recovery':
        final envelope = arg as JsonMap;
        final rumor = jsonEncode(envelope['rumor']);
        final recipient = envelope['recipient']! as String;
        return _signed(
          await (operation == 'wrap'
              ? signer.wrapWelcome(rumor, recipient)
              : signer.wrapGroupRecovery(rumor, recipient)),
        );
      case 'unwrap':
        final gift = _signed(await signer.unwrapGift(data));
        return jsonEncode({
          'rumor': jsonDecode(gift.rumorJson),
          'seal_pubkey': gift.sealPubkey,
          'wrap_id': gift.wrapId,
        });
      case 'publish':
        if (_closing || !await lock.verifyHeld() || _storageFailure != null) {
          return '"unreachable"';
        }
        final request = arg as JsonMap;
        if (_unreadableRooms.contains(request['room'])) return '"unreachable"';
        final secondary = request['secondary'] == true;
        if (secondary && (_foregroundSends > 0 || _foregroundResume || _liveIngressWaiting)) {
          return '"unreachable"';
        }
        final event = NostrEvent.fromJson(request['event']! as JsonMap);
        if (testRelays && event.kind == 445) _trace(event, request);
        final reply = await relay.publish(request['relay']! as String, event, secondary: secondary);
        if (event.kind == 445 && (reply == 'accepted' || reply == 'duplicate')) {
          _rememberGroupEvent(event.id);
        }
        return jsonEncode(reply);
      case 'subscriptions':
        final request = arg as JsonMap;
        await relay.applySubscriptions(
          _unreadableRooms.isEmpty
              ? request
              : {
                  ...request,
                  'subscriptions': [
                    for (final subscription in (request['subscriptions']! as List).cast<JsonMap>())
                      if (!_unreadableRooms.contains(subscription['group'])) subscription,
                  ],
                },
        );
        return 'null';
      default:
        throw StateError('unknown_session_callback');
    }
  }

  Future<void> _save(Future<List<KvOp>> Function() buildOps) =>
      _write((expectation) async => _images.commit(await buildOps(), expectation));

  Future<T> _write<T>(Future<T> Function(Uint8List? expectation) action) {
    final write = _writes.then((_) async {
      final error = _storageFailure;
      if (error != null) throw SessionMessagingFailure(error);
      final probe = storageConformance;
      final held = probe == null ? false : await probe.beforeWrite(_messageType);
      final expectation = probe?.useExpectation(_messageType, _images.token) ?? _images.token;
      final before = identical(expectation, _images.token) ? null : await storageConformanceEvidence();
      try {
        return await action(expectation);
      } on StorageException catch (error) {
        _storageFailure = storageNetFailure(error.failure);
        if (before != null) {
          probe!.writeRejected(error.failure, {'before': before, 'after': await storageConformanceEvidence()});
        }
        rethrow;
      } on Object {
        _storageFailure = NetFailure.storageUnavailable;
        throw const StorageException(StorageFailure.unavailable);
      } finally {
        if (held) probe.writeSettled();
      }
    });
    _writes = write.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return write;
  }

  /// Provides equality evidence for conformance without returning records or session identifiers.
  Future<Map<String, Object?>> storageConformanceEvidence() async {
    if (storageConformance == null) throw StateError('conformance_disabled');
    Future<String?> digest(String key) async {
      final bytes = await _store.get(key);
      if (bytes == null) return null;
      return SessionStorageConformance.digest(bytes);
    }

    return {
      'image': await digest(SessionImageStore.imageKey),
      'orphan': await digest(_orphanKey),
      'writeToken': await digest(wtokenKey),
      'unreadable': _unreadableRooms.length,
    };
  }

  Future<List<JsonMap>> _refreshRooms() async {
    final existing = (await _raw('groups', const {}) as List<Object?>).cast<JsonMap>();
    final rooms = [
      for (final room in existing)
        if (_unreadableRooms.contains(room['id'])) {...room, 'health': 'unreadable'} else room,
    ];
    _knownRooms
      ..clear()
      ..addAll(rooms);
    _emitRooms();
    _emitStatus();
    return rooms;
  }

  List<JsonMap> _projectedRooms() {
    final relay = _relay;
    if (relay == null) return const [];
    return [
      // MLS-only fixture rooms have no corresponding Flutter contacts.
      for (final room in _knownRooms.where((room) => _conformanceFixtureRooms?.contains(room['id']) != true))
        if ((room['health'] == 'ok' ||
                room['health'] == 'sending' ||
                (room['health'] == 'stuck' && room['publication_stuck'] == true)) &&
            (_roomWriteRelays(relay, room).isEmpty || relay.groupHistoryStuck(room['id']! as String)))
          {...room, 'health': 'stuck', 'publication_stuck': false, 'publication_stuck_at_ms': null}
        else
          room,
    ];
  }

  void _emitRooms() {
    if (!_started || _relay == null) return;
    _events.add({'type': 'groups', 'groups': _projectedRooms()});
  }

  Set<String> _roomWriteRelays(SessionRelayTransport relay, JsonMap room) => {
    for (final raw in (room['relays']! as List).cast<String>())
      if (relay.writeRelay(raw) case final String url) url,
  };

  int _roomOpenCount(SessionRelayTransport relay, JsonMap room) =>
      _roomWriteRelays(relay, room).where((url) => relay.groupOpenOn(room['id']! as String, url)).length;

  JsonMap _roomRoutes(String group) {
    final relay = _relay!;
    final room = _projectedRooms().where((room) => room['id'] == group).firstOrNull;
    return {
      'health': room?['health'],
      'my_open': writeRelays.where(relay.pool.isOpen).length,
      'room_open': room == null ? 0 : _roomOpenCount(relay, room),
    };
  }

  void _emitStatus() {
    final relay = _relay;
    if (!_started || relay == null) return;
    _events.add({
      'type': 'status',
      'my_open': writeRelays.where(relay.pool.isOpen).length,
      'room_open': {for (final room in _knownRooms) room['id'] as String: _roomOpenCount(relay, room)},
    });
  }

  bool get _historyAvailable => _started && !_closing && _storageFailure == null;

  Future<SessionHistoryCursor?> _beginHistory(String group, String relay) async {
    if (_conformance && testRelays) {
      // Delay the real subscription without blocking the session command queue.
      final before = globalContext.getProperty<JSFunction?>('ilchonTestBeforeRoomHistory'.toJS);
      if (before != null) {
        await (before.callAsFunction(null, group.toJS) as JSPromise<JSAny?>).toDart;
      }
    }
    return _serial(() async {
      if (!_historyAvailable) return null;
      final response = await _raw('history_begin', {'group': group, 'relay': relay}) as JsonMap;
      return (since: response['since']! as int, generation: response['generation']! as String);
    });
  }

  Future<bool> _endHistory(SessionHistoryAttempt attempt, bool Function() isCurrent, {required bool stuck}) =>
      _serial(() async {
        if (!_historyAvailable || !isCurrent()) return false;
        await _drainInputs();
        if (!_historyAvailable || !isCurrent()) return false;
        final response = await _raw(stuck ? 'history_stuck' : 'history_finish', {
          'group': attempt.group,
          'relay': attempt.relay,
          'generation': attempt.generation,
        }) as JsonMap;
        return response['applied'] == true;
      });

  void _queueInput(String relay, NostrEvent event) {
    if (_closing) return;
    _pendingInputs.putIfAbsent((relay, event.id), () => event);
    final transport = _relay;
    if (_historyAvailable && transport != null && _newLiveInput(transport, relay, event)) {
      transport.yieldSecondaryPublishes();
    }
    if (_ingestQueued || _storageFailure != null) return;
    _ingestQueued = true;
    _background(() async {
      try {
        await _drainInputs();
      } finally {
        _ingestQueued = false;
        final next = _pendingInputs.entries.firstOrNull;
        if (next != null && _historyAvailable) {
          _queueInput(next.key.$1, next.value);
        }
      }
    });
  }

  String? _historyTag(NostrEvent event) => event.kind == 445
      ? event.tags.where((tag) => tag.length > 1 && tag.first == 'h').firstOrNull?.elementAt(1)
      : null;

  bool get _liveIngressWaiting {
    final transport = _relay;
    return _historyAvailable &&
        _pendingInputs.entries.any((entry) => _newLiveInput(transport, entry.key.$1, entry.value));
  }

  // Keep ingesting repeat frames for their per-relay history cursors. Only new
  // live work can preempt the secondary publications that generated the repeats.
  bool _newLiveInput(SessionRelayTransport? transport, String relay, NostrEvent event) =>
      !_recentGroupEvents.contains(event.id) && transport?.caughtUp(relay, event) == true;

  void _rememberGroupEvent(String id) {
    if (_recentGroupEvents.add(id) && _recentGroupEvents.length > _recentGroupEventLimit) {
      _recentGroupEvents.remove(_recentGroupEvents.first);
    }
  }

  bool _liveHistoryDrained(MapEntry<(String, String), NostrEvent> entry) {
    final group = _historyTag(entry.value);
    if (group == null || _relay?.caughtUp(entry.key.$1, entry.value) != true) {
      return false;
    }
    return !_pendingInputs.entries.any((pending) => pending.key != entry.key && _historyTag(pending.value) == group);
  }

  Future<void> _drainInputs() async {
    if (!_historyAvailable) return;
    final batch = _pendingInputs.entries.toList()..sort((a, b) => a.value.createdAt.compareTo(b.value.createdAt));
    for (final entry in batch) {
      if (_closing) break;
      final relay = entry.key.$1;
      final event = entry.value;
      try {
        final result = await _raw('ingest', {
          'event': event.fields,
          'relay': relay,
          if (_liveHistoryDrained(entry)) 'live_drained': true,
        }) as JsonMap;
        if (event.kind == 445) {
          switch (result['outcome']) {
            case 'processed' || 'duplicate':
              _rememberGroupEvent(event.id);
            case 'resource_refused':
              _relay?.retryHistory(relay, event);
          }
        }
      } on SessionMessagingFailure {
        if (_storageFailure != null) rethrow;
        if (event.kind == 445) _relay?.retryHistory(relay, event);
      }
      _pendingInputs.remove(entry.key);
    }
    if (batch.isNotEmpty && !_closing) await _refreshRooms();
  }

  void _onLife(LifecycleSignal signal) {
    if (signal.kind == LifecycleKind.visible ||
        signal.kind == LifecycleKind.pageshow ||
        signal.kind == LifecycleKind.online) {
      _wake();
    }
  }

  void _wake({bool reopened = false, bool immediate = false, bool foreground = false}) {
    _wakeOnSocket |= reopened;
    _wakeForSend |= foreground;
    if (!_started || _closing) return;
    if (_wakeQueued) {
      _wakeAgain = true;
      return;
    }
    if (_wakeTimer.isActive && !immediate) return;
    final freezeTimer = _conformance && consumeSessionTimerCrashProbe();
    _wakeTimer.schedule(immediate ? Duration.zero : const Duration(milliseconds: 250), () {
      if (freezeTimer) return;
      _wakeQueued = true;
      _background(() async {
        var held = false;
        try {
          if (!_started || _closing) return;
          held = await lock.verifyHeld();
          if (!held) {
            lifecycle.reload();
            return;
          }
          final reconnect = _wakeOnSocket;
          _wakeOnSocket = false;
          _foregroundResume = _wakeForSend;
          _wakeForSend = false;
          _wakeAgain = false;
          await _ensureLists();
          final response = await _raw('resume', {'wake': reconnect});
          _checkRetainedCommit(response);
          if (_inviteRef == null) await _ensureKeyPackage();
          await _refreshRooms();
        } finally {
          _foregroundResume = false;
          _wakeQueued = false;
          if (held && _started && !_closing) {
            if (_wakeAgain) {
              _wake(immediate: true);
            } else {
              _wakeTimer.pollIfIdle(() => _wake());
            }
          }
        }
      });
    });
    if (freezeTimer) unawaited(pauseAtSessionCheckpoint('CP-08'));
  }

  void _background(Future<void> Function() work) {
    unawaited(
      _serial(work).then<void>(
        (_) {},
        onError: (Object _, StackTrace _) {
          if (_storageFailure == NetFailure.reloadRequired || lock.lockLost) {
            lifecycle.reload();
          }
        },
      ),
    );
  }

  void _checkRetainedCommit(Object? response) {
    final relay = _relay;
    if (_closing || relay == null || response is! JsonMap) return;
    final retained = response['retained_commits'];
    if (retained is! List<Object?>) return;
    final commits = retained.whereType<JsonMap>();
    final ids = commits.map((commit) => commit['event_id']).whereType<String>().toSet();
    _commitRecheckAt.removeWhere((id, _) => !ids.contains(id));
    if (_commitQueryRunning) return;

    final now = clock.now().epochMs;
    for (final commit in commits) {
      if (commit
          case {
            'event_id': final String id,
            'acknowledged_relay': final String approvingRelay,
            'check_at_ms': final int checkAt,
          }
          when checkAt <= now && (_commitRecheckAt[id] ?? 0) <= now) {
        _commitQueryRunning = true;
        unawaited(_queryRetainedCommit(relay, approvingRelay, id));
        return;
      }
    }
  }

  Future<void> _queryRetainedCommit(SessionRelayTransport relay, String approvingRelay, String id) async {
    // The read can wait for EOSE without blocking the profile's serialized work.
    final missing = await relay
        .commitMissing(approvingRelay, id)
        .then((missing) => missing, onError: (Object _, StackTrace _) => false);
    _background(() async {
      if (!identical(_relay, relay)) return;
      _commitQueryRunning = false;
      if (_closing || !_started) return;
      _commitRecheckAt[id] = clock.now().epochMs + _retainedCommitRecheck.inMilliseconds;
      if (!missing) return;
      if (!await lock.verifyHeld()) {
        lifecycle.reload();
        return;
      }
      if (_closing) return;
      // Rust rechecks the retained record before staging its original signed bytes.
      final result = await _raw('republish_same_bytes', {'event_id': id, 'now_ms': clock.now().epochMs});
      if (result is JsonMap && result['staged'] == true) _wake(immediate: true);
    });
  }

  Future<void> _ensureLists() async {
    final relay = _relay!;
    const listKinds = [10002, 10050];
    if (listKinds.every((kind) => lookupRelays.any((url) => _listAcks.contains((url, kind))))) {
      return;
    }
    if (!writeRelays.any(relay.pool.isOpen)) return;
    final saved = await _store.get(_listKey);
    final events = saved == null
        ? [
            NostrEvent.fromJson(
              jsonDecode(
                _signed(
                  await signer.signRelayList(10002, [
                    for (final target in writeRelays) ['r', target],
                  ], _nowS),
                ),
              ) as JsonMap,
            ),
            NostrEvent.fromJson(
              jsonDecode(
                _signed(
                  await signer.signRelayList(10050, [
                    for (final target in writeRelays) ['relay', target],
                  ], _nowS),
                ),
              ) as JsonMap,
            ),
          ]
        : (jsonDecode(utf8.decode(saved)) as List).cast<JsonMap>().map(NostrEvent.fromJson).toList();
    if (saved == null) {
      await _save(
        () async => [Put(_listKey, Uint8List.fromList(utf8.encode(jsonEncode(events.map((e) => e.fields).toList()))))],
      );
    }
    await Future.wait([
      for (final target in {...writeRelays, ...lookupRelays})
        if (relay.pool.isOpen(target))
          for (final event in events)
            if (!_listAcks.contains((target, event.kind))) _publishList(relay, target, event),
    ]);
  }

  final _listAcks = <(String, int)>{};

  Future<void> _publishList(SessionRelayTransport relay, String target, NostrEvent event) async {
    if (_closing || !await lock.verifyHeld()) return;
    final result = await relay.publish(target, event);
    if (result == 'accepted' || result == 'duplicate') {
      _listAcks.add((target, event.kind));
    }
  }

  Future<Object?> _ensureKeyPackage() async {
    final previous = _inviteRef;
    if (previous != null) {
      final pool = _relay!.pool as WebRelayPool;
      final present = await pool.hasVerified(
        writeRelays,
        {
          'kinds': [30443],
          'authors': [peer.hex],
          'ids': [previous],
        },
        verify: (event) async => event.id == previous && await _verified(event, peer.hex, 30443),
        timeout: const Duration(seconds: 15),
      );
      if (present != false) return {'ref': previous};
      return _raw('key_package', const {'replace_missing': true});
    }
    return _raw('key_package', const {});
  }

  Future<Object?> _openRoom(JsonMap input) async {
    final other = input['peer']! as String;
    final onlyRef = input['only_ref'] as String?;
    final [write, target] = await Future.wait([_listed(other, 10002, 'r'), _listed(other, 10050, 'relay')]);
    if (write.isEmpty) {
      throw const SessionMessagingFailure(NetFailure.peerInviteRefNotFound);
    }
    if (target.isEmpty) {
      throw const SessionMessagingFailure(NetFailure.inviteNotDelivered);
    }
    final keyPackages = await _query(write, {
      'kinds': [30443],
      'authors': [other],
      if (onlyRef != null) 'ids': [onlyRef],
    });
    if (!keyPackages.completed) {
      throw const SessionMessagingFailure(NetFailure.offline);
    }
    final candidates = keyPackages.events.where((e) => onlyRef == null || e.id == onlyRef).toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    for (final package in candidates) {
      if (!await _verified(package, other, 30443)) continue;
      try {
        return await _raw('create', {
          'peer': other,
          'package': package.fields,
          'peer_relays': target,
          'tag': input['tag'],
          if (input['operation'] != null) 'operation': input['operation'],
        }, exactInviteRef: onlyRef != null);
      } on SessionMessagingFailure catch (error) {
        if (error.failure != NetFailure.peerInviteRefInvalid || onlyRef != null) {
          rethrow;
        }
      }
    }
    // An unverified relay response does not establish that the QR is stale.
    throw const SessionMessagingFailure(NetFailure.peerInviteRefNotFound);
  }

  Future<List<String>> _listed(String identity, int kind, String tag) async {
    final relay = _relay!;
    Future<List<String>?> readLists(List<String> targets, Duration timeout) async {
      final read = await relay.query(targets, {
        'kinds': [kind],
        'authors': [identity],
      }, timeout: timeout);
      if (!read.completed) return null;
      final events = read.events.toList()..sort((a, b) => b.createdAt.compareTo(a.createdAt));
      for (final event in events) {
        if (event.createdAt > _nowS + const Duration(days: 1).inSeconds || !await _verified(event, identity, kind)) {
          continue;
        }
        return {
          for (final field in event.tags)
            if (field.length >= 2 && field.first == tag)
              if (relay.writeRelay(field[1]) case final String url) url,
        }.take(4).toList();
      }
      return [];
    }

    final primary = await readLists(lookupRelays, const Duration(seconds: 8));
    if (primary != null && primary.isNotEmpty) return primary;
    final queriedWrites = lookupRelays.map(relay.writeRelay).toSet();
    final fallback = await readLists(
      writeRelays.where((url) => !queriedWrites.contains(relay.writeRelay(url))).toList(),
      const Duration(seconds: 12),
    );
    if (fallback != null && fallback.isNotEmpty) return fallback;
    return primary ?? fallback ?? (throw const SessionMessagingFailure(NetFailure.offline));
  }

  Future<bool> _identityUsedElsewhere(int sinceMs) async {
    final read = await _query(writeRelays, {
      'kinds': [30443],
      'authors': [peer.hex],
      'since': sinceMs ~/ 1000,
      'limit': 20,
    });
    for (final event in read.events.take(20)) {
      if (event.createdAt <= sinceMs ~/ 1000 || !await _verified(event, peer.hex, 30443)) {
        continue;
      }
      final slot = event.tags.where((tag) => tag.length >= 2 && tag.first == 'd').firstOrNull;
      if (slot != null &&
          (slot[1] != _slot ||
              (event.id != _inviteRef && _inviteCreatedAt != null && event.createdAt > _inviteCreatedAt!))) {
        return true;
      }
    }
    return false;
  }

  Future<RelayRead> _query(List<String> relays, JsonMap filter) =>
      _relay!.query(relays, filter, timeout: const Duration(seconds: 15));

  Future<bool> _verified(NostrEvent event, String identity, int kind) async {
    final result = await signer.verifyRelayEvent(jsonEncode(event.fields), identity, kind);
    return result is CoreJsOk<bool> && result.value;
  }

  void _trace(NostrEvent event, JsonMap request) {
    final type = request['type'] ?? _messageType;
    if (type == null) return;
    final encoded = jsonEncode({
      'id': event.id,
      'group': event.tags.where((tag) => tag.length >= 2 && tag.first == 'h').firstOrNull?.last,
      'room': request['room'],
      'type': type,
      'appId': request['app_id'],
      'createdAtS': event.createdAt,
      'at': clock.now().epochMs,
    });
    web.console.info('ILCHON_TEST_GROUP_FRAME $encoded'.toJS);
  }
}

T _signed<T>(CoreJsResult<T> result) => switch (result) {
  CoreJsOk(:final value) => value,
  CoreJsFailure() => throw const StorageException(StorageFailure.unavailable),
};

String _hex(Uint8List bytes) => bytes.map((byte) => byte.toRadixString(16).padLeft(2, '0')).join();

NetFailure _mapCode(String code, {required bool exactInviteRef}) => switch (code) {
  'peer_invite_ref_invalid' => NetFailure.peerInviteRefInvalid,
  // Keep the existing candidate fallback for room opens without a scanned ref.
  'key_package' when !exactInviteRef => NetFailure.peerInviteRefInvalid,
  'kp_gone' || 'kp_expired' || 'invite_expired' => NetFailure.inviteExpired,
  'invite_not_delivered' => NetFailure.inviteNotDelivered,
  'room_missing' || 'unknown_group' => NetFailure.roomMissing,
  'room_unreadable' => NetFailure.roomUnreadable,
  'room_busy' => NetFailure.roomBusy,
  'persist' || 'image' || 'storage' || 'storage_unavailable' || 'host_call' => NetFailure.storageUnavailable,
  'storage_corrupt' => NetFailure.storageCorrupt,
  'reload_required' => NetFailure.reloadRequired,
  'closed' || 'route' || 'offline' => NetFailure.offline,
  'version' || 'operation' => NetFailure.versionMismatch,
  _ => NetFailure.roomUnreadable,
};
