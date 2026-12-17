import 'dart:async';
import 'dart:convert';

import '../../domain/identity/identity.dart';
import '../../domain/offer/offer.dart';
import '../../domain/payments/payments.dart';
import '../../domain/protection/protection.dart';
import '../../domain/shared/currency.dart';
import '../../domain/shared/instant.dart';
import '../../domain/shared/money.dart';
import '../../domain/shared/web_text.dart';
import '../../domain/wire/codec.dart';
import '../../domain/wire/messages.dart';
import '../codecs/rates_codec.dart';
import '../facade/ilchon_core.dart';
import '../lock/lock_session.dart';
import '../outbound/mint.dart';
import '../ports/clock.dart';
import '../ports/entropy.dart';
import '../ports/identity_derivation.dart';
import '../ports/messaging_network.dart';
import '../ports/net_types.dart';
import '../ports/private_record_store.dart';
import '../ports/profile_vault.dart';
import '../ports/result.dart';
import '../ports/secure_kv.dart';
import '../storage/format.dart';
import '../storage/records.dart';
import '../storage/stored_key.dart';
import 'channels.dart';
import 'names.dart';
import 'offers.dart';
import 'recovery.dart';
import 'state.dart';
import 'trades.dart';

typedef _IdentityPorts = ({MessagingNetwork network, PrivateRecordStore records});

final class _ActivationWork {
  int openRelays = 0;
  bool invitePending = true;
  bool inviteRunning = false;
  bool outboxPending = true;
  bool forceDone = true;
  bool recoveryPending = true;
  bool recoveryRunning = false;
  int recoveryRetryAt = 0;
  bool identityCheckRunning = false;
  Cancelable? identityTimer;
}

final _settingsKey = StoredKey.settings.pattern;

/// Port-only persistent core. The shell must acquire the profile lock before calling [start].
base class RealCore implements IlchonCore, ContactBackupControl {
  /// The empty price snapshot used when an application starts refreshing reference rates.
  static const initialRates = ExchangeRateBook.empty();

  /// Creates an inert core whose fixed ports are used for the first installed identity only.
  RealCore({
    required ProfileVault vault,
    required MessagingNetwork network,
    required PrivateRecordStore records,
    required Clock clock,
    required Entropy entropy,
    required IdentityDerivation identityDerivation,
    ProfileStorageFormat? storageFormat,
  }) : this._(
         vault: vault,
         fixedPorts: (network: network, records: records),
         recoveryRecords: records,
         clock: clock,
         entropy: entropy,
         identityDerivation: identityDerivation,
         storageFormat: storageFormat,
       );

  /// Obtains both active ports for the installed public key. Recovery reads use temporary handles.
  RealCore.withIdentityPorts({
    required ProfileVault vault,
    required FutureOr<({MessagingNetwork network, PrivateRecordStore records})> Function(PeerId) portsForIdentity,
    required PrivateRecordStore recoveryRecords,
    required Clock clock,
    required Entropy entropy,
    required IdentityDerivation identityDerivation,
    ProfileStorageFormat? storageFormat,
  }) : this._(
         vault: vault,
         portsForIdentity: portsForIdentity,
         recoveryRecords: recoveryRecords,
         clock: clock,
         entropy: entropy,
         identityDerivation: identityDerivation,
         storageFormat: storageFormat,
       );

  RealCore._({
    required this._vault,
    this._fixedPorts,
    this._portsForIdentity,
    required PrivateRecordStore recoveryRecords,
    required Clock clock,
    required Entropy entropy,
    required IdentityDerivation identityDerivation,
    this._storageFormat,
  }) : _derivation = identityDerivation,
       _state = CoreState(clock, entropy) {
    _gate = OutboundGate(_state, (peer) => _trades.basis(peer));
    _offers = CoreOffers(_state, _gate);
    _channels = CoreChannels(_state, _gate, _offers, _connect, _event, _maintenance);
    _trades = CoreTrades(_state, _gate, _offers);
    _recovery = CoreRecovery(
      _state,
      recoveryRecords,
      identityDerivation,
      _gate,
      onStatus: (status) => _backupStatus.set(status),
    );
    _state.changed = () {
      _checkStopped();
      _views();
    };
  }
  final ProfileVault _vault;
  final ProfileStorageFormat? _storageFormat;
  final _IdentityPorts? _fixedPorts;
  final FutureOr<_IdentityPorts> Function(PeerId)? _portsForIdentity;
  String? _fixedPortIdentity;
  PrivateRecordStore? _activeRecords;
  MessagingNetwork get _network => _gate.network;
  final IdentityDerivation _derivation;
  final CoreState _state;
  late final OutboundGate _gate;
  late final CoreOffers _offers;
  late final CoreChannels _channels;
  late final CoreTrades _trades;
  late final CoreRecovery _recovery;
  VaultSession? _session;
  _ActivationWork? _activation;
  LockSession? _lockSession;
  Future<void> _tail = Future.value();
  bool _disposed = false;
  bool _lockHeld = false;
  bool _hidden = false;
  bool _pageHidden = false;
  int _lastTick = 0;
  final _strand = <String, int>{};
  Cancelable? _timer;
  List<String>? _prepared;
  StreamSubscription<Object?>? _lockSubscription;
  List<StreamSubscription<Object?>>? _networkSubscriptions;
  final _boot = CoreView(CoreBoot.setup);
  VaultFailure? _bootFailure;
  final _me = CoreView<MeView?>(null);
  final _contacts = CoreView<List<ContactView>>(const []);
  final _myOffer = CoreView<MyOfferView?>(null);
  final _contactOffers = CoreView<List<ContactOfferView>>(const []);
  final _audience = CoreView<Map<PeerId, bool>>(const {});
  final _defaultAudience = CoreView<Map<PeerId, bool>>(const {});
  final _offerSendState = CoreView<OfferSendState>(const OfferSent());
  final _connect = CoreView<ConnectView>(const ConnectIdle());
  final _secretWords = CoreView<List<String>?>(null);
  final _openRelays = CoreView<int>(0);
  final _relockDelay = CoreView(RelockDelay.fiveMinutes);
  final _backupStatus = CoreView(BackupStatusView.initial);
  final _tradeViews = <PeerId, CoreView<TradeView?>>{};
  final _inboundCounts = <String, int>{};

  /// Lifecycle failures leave the existing vault intact.
  ViewStream<CoreBoot> get boot => _boot;

  /// The stored-profile failure accompanying the error state.
  VaultFailure? get bootFailure => _bootFailure;

  /// Completes when previously enqueued profile events have finished.
  Future<void> get idle => _tail;
  @override
  ViewStream<MeView?> get me => _me;
  @override
  ViewStream<List<ContactView>> get contacts => _contacts;
  @override
  ViewStream<MyOfferView?> get myOffer => _myOffer;
  @override
  ViewStream<List<ContactOfferView>> get contactOffers => _contactOffers;
  @override
  ViewStream<Map<PeerId, bool>> get audience => _audience;
  @override
  ViewStream<Map<PeerId, bool>> get defaultAudience => _defaultAudience;
  @override
  ViewStream<OfferSendState> get offerSendState => _offerSendState;
  @override
  ViewStream<ConnectView> get connect => _connect;
  @override
  ViewStream<List<String>?> get secretWords => _secretWords;
  @override
  ViewStream<int> get openRelays => _openRelays;
  @override
  ViewStream<RelockDelay> watchRelockDelay() => _relockDelay;
  @override
  ViewStream<BackupStatusView> get backupStatus => _backupStatus;
  @override
  ViewStream<TradeView?> tradeView(PeerId peer) => _tradeViews.putIfAbsent(peer, () => CoreView(_trade(peer.hex)));

  Future<T> _serial<T>(Future<T> Function() action) {
    final result = _tail.then((_) => action());
    _tail = result.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return result;
  }

  void _event(Future<void> Function() action) {
    final activation = _activation;
    if (_disposed || activation == null) return;
    unawaited(
      _serial(() async {
        if (_ready && identical(_activation, activation)) await action();
      }).catchError((Object _) {
        _checkStopped();
      }),
    );
  }

  bool get _ready => !_disposed && _boot.current == CoreBoot.ready;
  Future<Result<void, IlchonFailure>> _command(Future<void> Function() action) => _serial(() async {
    if (!_ready) return const Err(IlchonFailure.notSaved);
    try {
      await action();
      return const Ok(null);
    } on StorageException {
      _checkStopped();
      return const Err(IlchonFailure.notSaved);
    }
  });

  void _checkStopped() {
    if (_state.stopped) {
      _timer?.cancel();
      _activation?.identityTimer?.cancel();
      _activation = null;
      _channels.clearRuntime();
      _bootFailure = VaultFailure.storageUnavailable;
      _boot.set(CoreBoot.error);
    }
  }

  /// Inspects the stored profile before offering PIN entry. Networking starts after unlock.
  Future<Result<void, IlchonFailure>> start({required bool lockHeld}) => _serial(() async {
    if (_disposed || !lockHeld || _bootFailure == VaultFailure.replaced) return const Err(IlchonFailure.notSaved);
    _lockHeld = lockHeld;
    try {
      final storageFormat = _storageFormat;
      if (storageFormat != null) {
        await storageFormat.inspect(vaultPresent: await _vault.status() != null, wipe: _vault.wipe);
      }
      await _openLockSession();
      _bootFailure = null;
      _boot.set(_lockSession!.state is NoVault ? CoreBoot.setup : CoreBoot.locked);
      return const Ok(null);
    } on VaultException catch (error) {
      await _bootError(error.failure);
      return const Err(IlchonFailure.notSaved);
    } on StorageException catch (error) {
      await _bootError(_storageFailure(error.failure));
      return const Err(IlchonFailure.notSaved);
    }
  });

  Future<void> _openLockSession() async {
    if (_lockSession != null) return;
    final session = await LockSession.open(
      vault: _vault,
      clock: _state.clock,
      page: () => (hidden: _pageHidden, focused: !_pageHidden, blurCovers: true),
    );
    _lockSession = session;
    _lockSubscription = session.changes.listen((v) {
      if (v is Locked && _ready) _event(_lockNow);
    });
  }

  /// Prepares a new identity from exactly 128 bits of injected entropy.
  Future<Result<List<String>, CoreFailure>> prepareIdentity() => _serial(() async {
    if (_boot.current != CoreBoot.setup || _disposed) return const Err(CoreFailure.notAllowed);
    _prepared = Mnemonic.fromEntropy(_state.entropy.bytes(16)).words;
    return Ok(List.unmodifiable(_prepared!));
  });

  /// Installs the words previously prepared by [prepareIdentity].
  Future<Result<void, CoreFailure>> createIdentity({required String pin}) async {
    final prepared = _prepared;
    if (prepared == null) return const Err(CoreFailure.notAllowed);
    return createIdentityFromWords(prepared.join(' '), pin: pin);
  }

  /// Installs a validated explicit identity in an empty profile; recovery uses [restoreIdentity].
  Future<Result<void, CoreFailure>> createIdentityFromWords(String words, {required String pin}) => _serial(() async {
    if (_boot.current != CoreBoot.setup || !_lockHeld || _disposed) return const Err(CoreFailure.notAllowed);
    if (!validate(words)) return const Err(CoreFailure.badWords);
    final normalized = normalizeWords(words);
    final result = await _derivation.pubkeyOf(normalized);
    if (result is! Ok<String, IdentityFailure>) return const Err(CoreFailure.badWords);
    return _install({
      'id:record': {'words': normalized, 'createdAtS': _state.now ~/ 1000, 'pubkey': result.value},
    }, pin);
  });

  /// Checks and reads a temporary identity's list without changing the vault or sending peer messages.
  Future<Result<({bool found}), CoreFailure>> checkMnemonic(String words) => _serial(() async {
    if (_boot.current != CoreBoot.setup || _disposed) return const Err(CoreFailure.notAllowed);
    return _recovery.check(words);
  });

  /// Checks and decrypts a user-selected backup file for [words] without modifying the vault.
  Future<Result<({bool found}), CoreFailure>> checkMnemonicBackupFile(String words, String fileText) =>
      _serial(() async {
        if (_boot.current != CoreBoot.setup || _disposed) return const Err(CoreFailure.notAllowed);
        return _recovery.checkBackupFile(words, fileText);
      });

  /// Installs the exact checked list atomically with the identity, with every recovered contact excluded.
  Future<Result<void, CoreFailure>> restoreIdentity(String words, {required String pin}) => _serial(() async {
    if (_boot.current != CoreBoot.setup ||
        _disposed ||
        !_lockHeld ||
        _recovery.pending?.words != normalizeWords(words)) {
      return const Err(CoreFailure.notAllowed);
    }
    return _install(_recovery.restored(), pin);
  });
  Future<Result<void, CoreFailure>> _install(Map<String, Object?> initial, String pin) async {
    final peer = (initial['id:record']! as Record)['pubkey'];
    if (_fixedPortIdentity != null && _fixedPortIdentity != peer) return const Err(CoreFailure.notAllowed);
    try {
      final created = await _lockSession!.create(
        pin,
        initial: [for (final e in initial.entries) Put(e.key, encodeRecord(e.key, e.value))],
      );
      if (created is Err<void, LockFailure>) return const Err(CoreFailure.notSaved);
      _session = (_lockSession!.state as Unlocked).session;
      _state.kv = _session!.kv;
      _state.data = initial;
      _prepared = null;
      _recovery.pending = null;
      await _activate();
      return _ready ? const Ok(null) : const Err(CoreFailure.notSaved);
    } on VaultException catch (error) {
      await _openFailure(error.failure);
      return const Err(CoreFailure.notSaved);
    } on StorageException catch (error) {
      await _openFailure(_storageFailure(error.failure));
      return const Err(CoreFailure.notSaved);
    }
  }

  /// Opens the existing profile with the vault's PIN rate limit.
  Future<Result<void, IlchonFailure>> unlock({required String pin}) => _serial(() async {
    if (_disposed || !_lockHeld || _boot.current != CoreBoot.locked) return const Err(IlchonFailure.notSaved);
    try {
      final unlocked = await _lockSession!.unlock(pin);
      if (unlocked case Err<void, LockFailure>(:final error)) {
        if (error == LockFailure.storage) {
          await _bootError(_lockSession!.lastVaultFailure ?? VaultFailure.storageUnavailable);
        }
        return Err(switch (error) {
          LockFailure.wrongPin => IlchonFailure.wrongPin,
          LockFailure.pinWait => IlchonFailure.pinWait,
          _ => IlchonFailure.notSaved,
        });
      }
      _session = (_lockSession!.state as Unlocked).session;
      _state.kv = _session!.kv;
      _state.stopped = false;
      await _storageFormat?.migrate(_session!.kv);
      await _state.load();
      final id = _state.record('id:record')!;
      final derived = await _derivation.pubkeyOf(id['words']! as String);
      if (derived is! Ok<String, IdentityFailure> ||
          derived.value != id['pubkey'] ||
          _fixedPortIdentity != null && _fixedPortIdentity != derived.value) {
        throw const VaultException(VaultFailure.storageDamaged);
      }
      await _activate();
      return _ready ? const Ok(null) : const Err(IlchonFailure.notSaved);
    } on VaultException catch (error) {
      await _openFailure(error.failure);
      return Err(_vaultFailure(error.failure));
    } on StorageException catch (error) {
      await _openFailure(_storageFailure(error.failure));
      return const Err(IlchonFailure.notSaved);
    }
  });

  Future<void> _openFailure(VaultFailure failure) {
    if (failure == VaultFailure.storageUnavailable && _lockSession!.state is Locked) return _lockNow();
    return _bootError(failure);
  }

  Future<void> _activate() async {
    if (_lockSession!.state is! Unlocked) {
      await _lockNow();
      return;
    }
    final minutes = _state.record(_settingsKey)?['relockMin'];
    _updateRelockDelay(
      RelockDelay.values.firstWhere((delay) => delay.minutes == minutes, orElse: () => RelockDelay.fiveMinutes),
    );
    _boot.set(CoreBoot.starting);
    if (_gate.activeNetwork == null) {
      final ports = _fixedPorts ?? await _portsForIdentity!(PeerId(_state.me));
      if (_lockSession!.state is! Unlocked) {
        await _lockNow();
        return;
      }
      if (_fixedPorts != null) _fixedPortIdentity ??= _state.me;
      _gate.activeNetwork = ports.network;
      _activeRecords = ports.records;
    }
    final deleted = _gate.savedDeletions;
    final recalledRooms = await _prepareOutbox(deleted);
    final handoffs = await _trades.pendingHandoffs(recalledRooms: recalledRooms);
    final activation = _activation = _ActivationWork();
    if (_networkSubscriptions == null) {
      final subscriptions = <StreamSubscription<Object?>>[];
      _networkSubscriptions = subscriptions;
      void onNetworkEvent(Future<void> Function() action) => _event(() async {
        if (identical(_networkSubscriptions, subscriptions)) await action();
      });

      subscriptions.addAll([
        _network.statusChanges.listen(
          (v) => onNetworkEvent(() async {
            final work = _activation!;
            final opened = v.myOpen > work.openRelays;
            if (opened && work.openRelays == 0) {
              _channels.resume();
              if (!_hidden) _checkIdentity(work);
            }
            work.openRelays = v.myOpen;
            _openRelays.set(v.myOpen);
            _offers.resetRetry();
            if (opened) {
              work.invitePending = true;
              work.recoveryRetryAt = 0;
            }
            work.forceDone = true;
            await _maintainActiveProfile(work);
          }),
        ),
        _network.healthChanges.listen(
          (_) => onNetworkEvent(() async {
            await _maintenanceStep(_channels.ensure);
            if (_ready) await _maintenance();
          }),
        ),
        _network.invites.listen(
          (v) => onNetworkEvent(() async {
            await _channels.onInvite(v);
            await _maintenance();
          }),
        ),
        _network.sendUpdates.listen((v) => onNetworkEvent(() => _sendUpdate(v))),
        _network.myInviteRefChanges.listen((_) => onNetworkEvent(_channels.inviteRefChanged)),
      ]);
    }
    final started = await _network.start(
      lockHeld: _lockHeld,
      recallBeforePublish: deleted.map(PeerId.new).toSet(),
      recallRoomsBeforePublish: recalledRooms,
    );
    if (_lockSession!.state is! Unlocked) {
      await _lockNow();
      return;
    }
    if (started case Err<void, NetFailure>(:final error)) {
      throw VaultException(error.vaultFailureOnOpen);
    }
    await _channels.recoverAccepts();
    await _trades.restoreHandoffs(handoffs);
    if (_lockSession!.state is! Unlocked) {
      await _lockNow();
      return;
    }
    _boot.set(CoreBoot.ready);
    _network.attachInbox((inbound) => _acceptInbound(inbound, activation));
    _channels.resume(fresh: true);
    activation.openRelays = _network.status.myOpen;
    _openRelays.set(activation.openRelays);
    _offers.resetRetry();
    _lastTick = _state.now;
    _checkIdentity(activation);
    _arm();
    _views();
    _event(() => _maintainActiveProfile(activation));
  }

  Future<void> _confirmInvite(_ActivationWork work) async {
    if (work.inviteRunning) return;
    work.inviteRunning = true;
    final network = _network;
    try {
      await _gate.publishInvite();
      work.invitePending = network.myInviteRef == null;
    } catch (_) {
      work.invitePending = true;
    } finally {
      work.inviteRunning = false;
    }
  }

  Future<void> _maintainActiveProfile(_ActivationWork work) async {
    if (work.invitePending) unawaited(_confirmInvite(work));
    _startRecovery(work);
    if (work.outboxPending) work.outboxPending = !await _reconcileOutbox();
    if (!_ready) return;
    await _maintenanceStep(_channels.ensure);
    if (!_ready) return;
    final cleaned = await _maintenanceStep(() => _maintenance(forceDone: work.forceDone));
    if (cleaned) work.forceDone = false;
  }

  Future<bool> _maintenanceStep(Future<void> Function() action) async {
    try {
      await action();
      return true;
    } catch (_) {
      _checkStopped();
      return false;
    }
  }

  Future<bool> _reconcileOutbox() async {
    var reconciled = true;
    for (final peer in _state.peers) {
      final room = _state.room(peer);
      if (room == null) continue;
      final cleaned = await _maintenanceStep(() async {
        final pending = await _network.pendingOutbox(RoomId(room));
        final next = _state.copy();
        final saved = (_state.data['ob:pending:$room'] as List<Object?>? ?? []).cast<String>().toSet();
        next['ob:pending:$room'] = saved
            .where((key) => pending.contains(OutboxKey(key)) || _trades.tracks(key))
            .toList();
        for (final key in next.keys.where((k) => k.startsWith('of:aud:') && k.endsWith(':$peer'))) {
          final last = (next[key]! as Record)['last'] as Record?;
          if (last != null && last['published'] != true && !pending.contains(OutboxKey(last['key']! as String))) {
            last['lost'] = true;
          }
        }
        await _state.commit(next);
      });
      if (!cleaned) reconciled = false;
      if (!_ready) return false;
    }
    return reconciled;
  }

  Future<Set<RoomId>> _prepareOutbox(Set<String> deleted) async {
    final recalled = {
      for (final peer in deleted)
        if (_state.room(peer) case final room?) RoomId(room),
    };
    final next = _state.copy();
    final missing = {
      ..._state.damagedOutboxRooms,
      for (final peer in _state.peers)
        if (_state.room(peer) case final room?)
          if (!next.containsKey('ob:pending:$room')) room,
    };
    for (final id in missing) {
      final room = RoomId(id);
      if (recalled.contains(room)) continue;
      try {
        next['ob:pending:$id'] = (await _gate.pendingNonHello(room)).map((key) => key.value).toList();
      } on VaultException {
        rethrow;
      } catch (_) {
        recalled.add(room);
      }
    }
    await _state.commit(next);
    return recalled;
  }

  void _requestRecovery() {
    final work = _activation;
    if (work == null || !_ready) return;
    work.recoveryPending = true;
    work.recoveryRetryAt = 0;
    _startRecovery(work);
  }

  void _startRecovery(_ActivationWork work) {
    if (!work.recoveryPending || work.recoveryRunning || _state.now < work.recoveryRetryAt) return;
    work.recoveryRunning = true;
    work.recoveryPending = false;
    bool active() => _ready && identical(_activation, work);
    final records = _activeRecords!;
    unawaited(() async {
      var synced = false;
      try {
        synced = await _recovery.sync(
          records,
          active: active,
          commit: <T>(action) => _serial<T?>(() async => active() ? await action() : null),
        );
      } catch (_) {
        if (active()) _checkStopped();
      } finally {
        work.recoveryRunning = false;
      }
      if (!active()) return;
      if (!synced) {
        work.recoveryPending = true;
        work.recoveryRetryAt = _state.now + 10000;
      }
      _startRecovery(work);
    }());
  }

  void _arm() {
    _timer?.cancel();
    _timer = _state.clock.after(
      const Duration(seconds: 2),
      () => _event(() async {
        try {
          await _maintenanceStep(_channels.tick);
          if (!_ready) return;
          await _maintenanceStep(_strandTick);
          if (!_ready) return;
          await _maintainActiveProfile(_activation!);
        } finally {
          if (_ready) _arm();
        }
      }),
    );
  }

  void _checkIdentity(_ActivationWork work, {bool refreshRecovery = false}) {
    if (!_ready || !identical(_activation, work) || work.identityCheckRunning) return;
    work.identityCheckRunning = true;
    work.identityTimer?.cancel();
    final since = Instant((_state.record('id:record')!['createdAtS']! as num).toInt() * 1000);
    final network = _network;
    final deadline = Completer<bool>();
    final timeout = _state.clock.after(const Duration(seconds: 15), () => deadline.complete(false));
    unawaited(() async {
      var replaced = false;
      try {
        replaced = await Future.any([deadline.future, network.identityUsedElsewhere(since: since)]);
      } catch (_) {
        // One unavailable lookup does not invalidate a working local profile.
      } finally {
        timeout.cancel();
      }
      await _serial(() async {
        if (!_ready || !identical(_activation, work)) return;
        work.identityCheckRunning = false;
        if (replaced) {
          try {
            await _storageFormat?.markReplaced();
          } catch (_) {
            // Close the superseded session even when the marker cannot be saved.
          }
          await _bootError(VaultFailure.replaced);
          return;
        }
        work.identityTimer = _state.clock.after(
          const Duration(minutes: 10),
          () => _checkIdentity(work, refreshRecovery: true),
        );
        if (refreshRecovery) _requestRecovery();
      });
    }());
  }

  Future<void> _strandTick() async {
    final elapsed = (_state.now - _lastTick).clamp(0, 4000);
    _lastTick = _state.now;
    final status = _network.status;
    for (final peer in _state.peers) {
      final room = _state.room(peer);
      if (room == null) continue;
      if ((status.roomOpen[RoomId(room)] ?? 0) > 0) {
        _strand[room] = 0;
      } else if (!_hidden && status.myOpen > 0) {
        _strand[room] = (_strand[room] ?? 0) + elapsed;
      }
      if ((_strand[room] ?? 0) >= 90000) {
        await _channels.reopen(peer);
      }
    }
  }

  /// Pauses visible-time channel accounting while the shell is hidden.
  Future<void> setHidden(bool hidden) {
    _pageHidden = hidden;
    _lockSession?.pageEvent(hidden ? const RelockHide() : const RelockShow());
    return _serial(() async {
      if (_ready) await _strandTick();
      final resumed = _hidden && !hidden;
      _hidden = hidden;
      _channels.hidden = hidden;
      if (!hidden && _ready && _lockSession?.state is Unlocked) {
        _channels.resume();
        if (resumed) {
          await _maintenanceStep(_maintenance);
          _checkIdentity(_activation!, refreshRecovery: true);
        }
      }
    });
  }

  /// Resumes transport work and returns the number of currently open relay connections.
  Future<({int opened})> reconnect() => _serial(() async {
    if (!_ready) return (opened: 0);
    _channels.resume();
    _offers.resetRetry();
    final work = _activation!;
    work.invitePending = true;
    work.forceDone = true;
    _requestRecovery();
    await _maintainActiveProfile(work);
    return (opened: _network.status.myOpen);
  });

  Future<void> _maintenance({bool forceDone = false}) async {
    final aged = _state.copy();
    for (final peer in _state.peers) {
      final incoming = aged['of:in:$peer'] as Record?;
      if (incoming?['state'] == 'shown' && _state.now - (incoming!['receivedAt']! as num) > 608400000) {
        final notice = incoming['notice']! as Record;
        aged['of:in:$peer'] = {
          'state': 'gone',
          'id': notice['id'],
          'lastNotice': notice,
          'seenN': incoming['seenN'],
          'room': incoming['room'],
        };
      }
    }
    await _state.commit(aged);
    final mine = _state.record('of:mine');
    if (mine != null && _state.now - (mine['postedAt']! as num) >= 604800000) {
      final next = _state.copy();
      _offers.withdraw(next);
      await _state.commit(next);
    }
    await _channels.recoverAccepts();
    await _offers.flush();
    await _trades.flushDone(force: forceDone);
    for (final room in await _network.rooms()) {
      if (_channels.pendingRepair(room.peer, room.id) == null) await _gate.forget(room.id, peer: room.peer);
    }
    _views();
  }

  Future<void> _sendUpdate(SendUpdate update) async {
    if (!await _offers.update(update)) await _trades.update(update);
    if (update.s != SendState.stuck) {
      final item = _gate.receiptKeys.remove(update.r.value);
      if (item != null) {
        final next = _state.copy();
        (next['ob:pending:${item.room}'] as List<Object?>?)?.remove(item.key);
        await _state.commit(next);
      }
      for (final key in _state.data.keys.where((k) => k.startsWith('ob:pending:')).toList()) {
        if ((_state.data[key]! as List<Object?>).isEmpty) continue;
        final pending = await _network.pendingOutbox(RoomId(key.substring(11)));
        final next = _state.copy();
        (next[key]! as List<Object?>).cast<String>().removeWhere(
          (key) => !pending.contains(OutboxKey(key)) && !_trades.tracks(key),
        );
        await _state.commit(next);
      }
    }
    if (update.s == SendState.resendNeeded) await _network.dropResend(update.r);
    await _maintenance();
  }

  Future<void> _acceptInbound(InboundMessage inbound, _ActivationWork activation) async {
    if (inbound.sender.hex == _state.me ||
        (_state.data['in:seen'] as List<Object?>? ?? []).contains(inbound.messageId)) {
      return;
    }
    final peer = inbound.sender.hex;
    final count = _inboundCounts[peer] ?? 0;
    if (count >= 1000) throw StateError('inbox full');
    _inboundCounts[peer] = count + 1;
    try {
      while (true) {
        final pending = await _serial(() async {
          if (!identical(activation, _activation)) throw const StorageException(StorageFailure.locked);
          final repair = _channels.pendingRepair(inbound.sender, inbound.room);
          if (repair != null) return (repair: repair);
          await _inbound(inbound);
          return null;
        });
        if (pending == null) return;
        await pending.repair;
      }
    } finally {
      final left = _inboundCounts[peer]! - 1;
      if (left == 0) {
        _inboundCounts.remove(peer);
      } else {
        _inboundCounts[peer] = left;
      }
    }
  }

  Future<void> _inbound(InboundMessage inbound) async {
    if (!_ready) throw const StorageException(StorageFailure.locked);
    final seen = (_state.data['in:seen'] as List<Object?>? ?? []);
    if (inbound.sender.hex == _state.me || seen.contains(inbound.messageId)) return;
    final msg = decodeWire(inbound.content);
    final peer = inbound.sender.hex;
    final wasLive = _state.live(peer);
    final next = _state.copy();
    if (msg is Hello) {
      await _channels.onHello(inbound, msg, next);
    } else if (msg is UnknownWire && msg.t == 'hello' && !_state.live(peer) && _gate.scanned(peer)) {
      next.remove('rel:scan:$peer');
      _connect.set(const ConnectFailed(ConnectFailure.peerNewer));
    } else if (_state.live(peer) && _state.room(peer) == inbound.room.value) {
      final channel = next['ch:$peer'] as Record?;
      if (channel != null && channel['peerSentAtS'] == null && inbound.claimedAtS <= _state.now ~/ 1000 + 600) {
        channel['peerSentAtS'] = inbound.claimedAtS;
      }
      switch (msg) {
        case OfferMsg() || Withdraw():
          _offers.receive(next, peer, inbound.room.value, msg!);
        case Chat() || Done():
          _trades.receive(next, peer, msg!, inbound.claimedAtS);
        case Reads(:final reads):
          next['rel:reads:$peer'] = reads.toList()..sort();
        case UnknownWire():
          final history = (next['tr:room:$peer'] as List<Object?>? ?? []).toList();
          if (!history.cast<Record>().any((e) => e['kind'] == 'peerNewer')) {
            history.add(_state.line(peer, 'peerNewer', mine: false));
            next['tr:room:$peer'] = history;
          }
        default:
          break;
      }
    }
    final ids = [...seen, inbound.messageId];
    next['in:seen'] = ids.length > 500 ? ids.sublist(ids.length - 500) : ids;
    await _state.commit(next);
    final linked = !wasLive && _state.live(peer);
    if (msg is Hello) await _channels.afterHello(peer, msg, linked: linked);
    if (msg is UnknownWire && msg.t == 'hello' && !wasLive) await _gate.forget(inbound.room);
    if (linked) await _announceReads(peer);
    await _maintenance();
    if (linked) _requestRecovery();
  }

  Future<void> _announceReads(String peer) async {
    final room = _state.room(peer);
    if (room == null || !_gate.usable(peer)) return;
    const kinds = {'hello', 'offer', 'withdraw', 'chat', 'done', 'push', 'reads'};
    final key = OutboxKey(_state.id());
    final next = _state.copy();
    next['rel:myreads'] = kinds.toList()..sort();
    next['ob:pending:$room'] = [...?next['ob:pending:$room'] as List<Object?>?, key.value];
    await _state.commit(next);
    await _gate.send(peer, room, const Reads(kinds), key);
  }

  @override
  Future<Result<void, IlchonFailure>> postOffer(OfferInput input) => _serial(() async {
    if (!_ready) return const Err(IlchonFailure.notSaved);
    if (!_offers.valid(input)) return const Err(IlchonFailure.invalidOffer);
    try {
      _offers.resetRetry();
      final next = _state.copy();
      _offers.post(next, input);
      if (!_offers.canAllocate(next)) return const Err(IlchonFailure.invalidOffer);
      await _state.commit(next);
      await _maintenance();
      return const Ok(null);
    } on StorageException {
      _checkStopped();
      return const Err(IlchonFailure.notSaved);
    }
  });

  /// Uses the same direction/currency replacement rules as [postOffer].
  Future<Result<void, IlchonFailure>> editOffer(OfferInput input) => postOffer(input);
  @override
  Future<Result<void, IlchonFailure>> withdrawOffer() => _serial(() async {
    if (!_ready) return const Err(IlchonFailure.notSaved);
    try {
      _offers.resetRetry();
      final next = _state.copy();
      _offers.withdraw(next);
      if (!_offers.canAllocate(next)) return const Err(IlchonFailure.invalidOffer);
      await _state.commit(next);
      await _maintenance();
      return const Ok(null);
    } on StorageException {
      _checkStopped();
      return const Err(IlchonFailure.notSaved);
    }
  });
  Future<Result<void, IlchonFailure>> _audienceChange(PeerId peer, bool include) => _serial(() async {
    if (!_ready) return const Err(IlchonFailure.notSaved);
    if (!_state.live(peer.hex)) return const Err(IlchonFailure.noContact);
    try {
      _offers.resetRetry();
      final next = _state.copy();
      _offers.audience(next, peer.hex, include);
      if (!_offers.canAllocate(next)) return const Err(IlchonFailure.invalidOffer);
      await _state.commit(next);
      await _maintenance();
      return const Ok(null);
    } on StorageException {
      _checkStopped();
      return const Err(IlchonFailure.notSaved);
    }
  });
  @override
  Future<Result<void, IlchonFailure>> include(PeerId peer) => _audienceChange(peer, true);
  @override
  Future<Result<void, IlchonFailure>> exclude(PeerId peer) => _audienceChange(peer, false);
  @override
  Future<Result<void, IlchonFailure>> startConnect() => _command(() async {
    if (_network.myInviteRef == null) unawaited(_confirmInvite(_activation!));
    await _channels.show();
  });
  @override
  Future<Result<void, IlchonFailure>> submitScan(String text, {ScanVia via = ScanVia.camera}) =>
      _command(() => _channels.scan(text));
  @override
  Future<Result<void, IlchonFailure>> cancelConnect() => _command(() async {
    _channels.showing = false;
    _connect.set(const ConnectIdle());
  });

  /// Selects a received offer; omitting [offerId] selects my active offer. This sends no message.
  @override
  Future<Result<void, CoreFailure>> openTrade(PeerId peer, {String? offerId}) => _serial(() async {
    if (!_ready || !_state.live(peer.hex)) return const Err(CoreFailure.notReady);
    final next = _state.copy();
    if (!_trades.select(next, peer.hex, offerId)) return const Err(CoreFailure.noTradeBasis);
    try {
      await _state.commit(next);
      return const Ok(null);
    } on StorageException {
      _checkStopped();
      return const Err(CoreFailure.notSaved);
    }
  });
  @override
  Future<Result<void, IlchonFailure>> sendChat(PeerId peer, String text) => _serial(() async {
    if (!_ready) return const Err(IlchonFailure.notSaved);
    if (!_state.live(peer.hex)) return const Err(IlchonFailure.noContact);
    final clean = trimJsWhitespace(text);
    if (clean.length > 2000) return const Err(IlchonFailure.tooLong);
    if (clean.isEmpty) return const Ok(null);
    if (!_gate.allowsChat(peer.hex, clean)) return const Err(IlchonFailure.invalidAmount);
    final next = _state.copy();
    final line = _trades.text(next, peer.hex, clean);
    final id = line['id']! as String;
    if (!await _maintenanceStep(() => _state.commit(next))) return const Err(IlchonFailure.notSaved);
    if (line['status'] == 'failed') return const Ok(null);
    if (!await _maintenanceStep(() => _trades.hand(peer.hex, id))) {
      await _maintenanceStep(() => _trades.status(peer.hex, id, 'failed'));
    }
    return const Ok(null);
  });
  @override
  Future<Result<void, IlchonFailure>> retryChat(PeerId peer, String entryId) => _serial(() async {
    if (!_ready) return const Err(IlchonFailure.notSaved);
    if (!_state.live(peer.hex)) return const Err(IlchonFailure.noContact);
    final lines = _state
        .history(peer.hex)
        .where((e) => e['id'] == entryId && e['mine'] == true && e['kind'] == 'text' && e['status'] == 'failed');
    if (lines.isEmpty) return const Ok(null);
    if (!_gate.allowsChat(peer.hex, lines.first['text']! as String, entryId: entryId)) {
      return const Err(IlchonFailure.invalidAmount);
    }
    try {
      await _trades.hand(peer.hex, entryId);
      return const Ok(null);
    } on StorageException {
      _checkStopped();
      return const Err(IlchonFailure.notSaved);
    }
  });
  @override
  Future<Result<void, IlchonFailure>> markDone(PeerId peer, Money amount, {OfferUnit? unit}) => _serial(() async {
    if (!_ready) return const Err(IlchonFailure.notSaved);
    if (!_state.live(peer.hex)) return const Err(IlchonFailure.noContact);
    final next = _state.copy();
    if (!_trades.done(next, peer.hex, amount, unit: unit)) return const Err(IlchonFailure.invalidAmount);
    if (!_offers.canAllocate(next)) return const Err(IlchonFailure.invalidOffer);
    final line = (next['tr:room:${peer.hex}']! as List<Object?>).last! as Record;
    if (!await _maintenanceStep(() => _state.commit(next))) return const Err(IlchonFailure.notSaved);
    if (await _maintenanceStep(() => _trades.hand(peer.hex, line['id']! as String))) {
      await _maintenanceStep(_maintenance);
    }
    return const Ok(null);
  });

  /// Updates a local name, with no name in peer traffic.
  Future<Result<void, IlchonFailure>> renameContact(PeerId peer, String name) => _serial(() async {
    if (!_ready) return const Err(IlchonFailure.notSaved);
    if (!_state.live(peer.hex)) return const Err(IlchonFailure.noContact);
    try {
      final next = _state.copy();
      (next['rel:c:${peer.hex}']! as Record)['name'] = cleanCoreName(name);
      await _state.commit(next);
      _requestRecovery();
      return const Ok(null);
    } on StorageException {
      _checkStopped();
      return const Err(IlchonFailure.notSaved);
    }
  });

  /// Atomically removes the live relationship and offer ledger, then recalls every pending non-hello key.
  Future<Result<void, IlchonFailure>> deleteContact(PeerId peer) => _serial(() async {
    if (!_ready) return const Err(IlchonFailure.notSaved);
    if (!_state.live(peer.hex)) return const Err(IlchonFailure.noContact);
    try {
      final next = _state.copy();
      next['rel:t:${peer.hex}'] = {'at': _state.now};
      next.remove('rel:c:${peer.hex}');
      next.remove('rel:scan:${peer.hex}');
      next.remove('rel:confirm:${peer.hex}');
      for (final key in next.keys.where((k) => k.startsWith('of:aud:') && k.endsWith(':${peer.hex}')).toList()) {
        next.remove(key);
      }
      next.remove('of:in:${peer.hex}');
      next.remove('of:out:${peer.hex}');
      await _state.commit(next);
      await _gate.recallDeleted(peer.hex);
      await _channels.dropCandidates(peer.hex);
      _requestRecovery();
      return const Ok(null);
    } on StorageException {
      _checkStopped();
      return const Err(IlchonFailure.notSaved);
    }
  });

  @override
  Future<Result<void, IlchonFailure>> openSecretView({required String pin}) => _serial(() async {
    if (!_ready) return const Err(IlchonFailure.notSaved);
    _secretWords.set(null);
    try {
      _session = await _vault.unlock(pin);
      _state.kv = _session!.kv;
      _secretWords.set(List.unmodifiable((_state.record('id:record')!['words']! as String).split(' ')));
      return const Ok(null);
    } on VaultException catch (error) {
      return Err(_vaultFailure(error.failure));
    }
  });
  @override
  Future<Result<void, IlchonFailure>> closeSecretView() => _serial(() async {
    _secretWords.set(null);
    return const Ok(null);
  });

  @override
  Future<Result<void, IlchonFailure>> setRelockDelay(RelockDelay delay) => _command(() async {
    final next = _state.copy();
    next[_settingsKey] = {...await _readSettings(), 'relockMin': delay.minutes};
    await _state.commit(next);
    _updateRelockDelay(delay);
  });

  Future<Record> _readSettings() async {
    final saved = _state.record(_settingsKey);
    if (saved != null) return saved;
    final bytes = await _state.kv!.get(_settingsKey);
    if (bytes != null) {
      try {
        if (jsonDecode(utf8.decode(bytes)) case final Map<String, Object?> fields) {
          final settings = {...fields, 'relockMin': RelockDelay.fiveMinutes.minutes};
          encodeRecord(_settingsKey, settings);
          return settings;
        }
      } on FormatException {
        // The store's settings damage policy falls back to defaults.
      } on ArgumentError {
        // Other settings fields also fail frozen-format validation.
      }
    }
    return const {'sort': 'amount', 'relays': null, 'lnAddress': null, 'push': false};
  }

  void _updateRelockDelay(RelockDelay delay) {
    _lockSession!.lockAfter = delay.duration;
    _relockDelay.set(delay);
  }

  @override
  Future<Result<BackupStatusView, CoreFailure>> verifyBackup() async {
    if (_disposed || _boot.current != CoreBoot.ready) return const Err(CoreFailure.notReady);
    final work = _activation;
    final records = _activeRecords;
    if (!_lockHeld || work == null || records == null || _session == null) {
      return const Err(CoreFailure.notAllowed);
    }
    final prev = _backupStatus.current;
    _backupStatus.set(
      BackupStatusView(
        health: BackupHealth.checking,
        verifiedRelays: prev.verifiedRelays,
        totalRelays: prev.totalRelays,
        checkedAtMs: prev.checkedAtMs,
        contactCount: prev.contactCount,
      ),
    );
    try {
      await _recovery.sync(
        records,
        active: () => _ready && identical(_activation, work),
        commit: <T>(job) => _serial(() async {
          if (!_ready || !identical(_activation, work)) return null;
          return job();
        }),
      );
      if (!_ready || !identical(_activation, work)) return const Err(CoreFailure.notReady);
      return Ok(_backupStatus.current);
    } on RecordStoreException catch (error) {
      await _serial(() async {
        if (_ready && identical(_activation, work)) {
          _backupStatus.set(_recovery.evaluateStatus(const []));
        }
      });
      return Err(switch (error.failure) {
        RecordFailure.notAllowed => CoreFailure.notAllowed,
        RecordFailure.corrupt => CoreFailure.corrupt,
        _ => CoreFailure.network,
      });
    } catch (_) {
      await _serial(() async {
        if (_ready && identical(_activation, work)) {
          _backupStatus.set(_recovery.evaluateStatus(const []));
        }
      });
      return const Err(CoreFailure.network);
    }
  }

  @override
  Future<Result<String, CoreFailure>> exportBackupFile() async {
    if (_disposed || _boot.current != CoreBoot.ready) return const Err(CoreFailure.notReady);
    final records = _activeRecords;
    if (!_lockHeld || records == null || _session == null) return const Err(CoreFailure.notAllowed);
    return _serial(() async {
      if (!_ready) return const Err(CoreFailure.notReady);
      return _recovery.exportBackupFile(records);
    });
  }

  @override
  Future<Result<({int imported}), CoreFailure>> importBackupFile(String fileText) async {
    if (_disposed || _boot.current != CoreBoot.ready) return const Err(CoreFailure.notReady);
    final work = _activation;
    final records = _activeRecords;
    if (!_lockHeld || work == null || records == null || _session == null) {
      return const Err(CoreFailure.notAllowed);
    }
    final result = await _recovery.importBackupFile(
      records,
      fileText,
      active: () => _ready && identical(_activation, work),
      commit: <T>(job) => _serial(() async {
        if (!_ready || !identical(_activation, work)) return null;
        return job();
      }),
    );
    if (result case Ok()) {
      _requestRecovery();
      unawaited(_maintenanceStep(_channels.ensure));
    }
    return result;
  }

  /// Clears all in-memory secrets and suspends networking, retaining the stored profile.
  Future<void> lock() => _serial(_lockNow);

  Future<void> _lockNow() async {
    if (_boot.current != CoreBoot.error) await _suspendProfile(CoreBoot.locked);
  }

  Future<void> _bootError(VaultFailure failure) {
    _bootFailure = failure;
    return _suspendProfile(CoreBoot.error);
  }

  Future<void> _suspendProfile(CoreBoot target) async {
    _activation?.identityTimer?.cancel();
    _activation = null;
    _channels.clearRuntime();
    _recovery.clearRuntime();
    _timer?.cancel();
    try {
      await _gate.activeNetwork?.stop();
    } catch (_) {
      // Close the vault and discard its views even if transport shutdown fails.
    } finally {
      _lockSession?.lock();
      _clearProfileView(target);
    }
  }

  void _clearProfileView(CoreBoot target) {
    _secretWords.set(null);
    _session?.close();
    _session = null;
    _state.kv = null;
    _state.data = {};
    _openRelays.set(0);
    _boot.set(target);
    _views();
  }

  @override
  Future<String> supportLog() async {
    final count = _openRelays.current;
    return 'appState=${_boot.current.name}\nopenRelays=$count\nnetworkState=${count > 0 ? 'open' : 'offline'}\n';
  }

  @override
  Future<Result<void, IlchonFailure>> resetAll() => _serial(() async {
    if (_disposed) return const Err(IlchonFailure.resetFailed);
    try {
      _timer?.cancel();
      _activation?.identityTimer?.cancel();
      await _gate.activeNetwork?.stop();
      _channels.clearRuntime();
      if (_lockSession case final session?) {
        if (await session.wipe() is Err<void, LockFailure>) throw const VaultException(VaultFailure.resetFailed);
      } else {
        await _vault.wipe();
        await _openLockSession();
      }
      _activation = null;
      await _unsubscribeNetwork();
      _gate.activeNetwork = null;
      _gate.receiptKeys.clear();
      _activeRecords = null;
      _trades.clearRuntime();
      _offers.resetRetry();
      _recovery.clearRuntime();
      _strand.clear();
      _session = null;
      _state.kv = null;
      _state.stopped = false;
      _state.data = {};
      _state.damagedOutboxRooms.clear();
      _updateRelockDelay(RelockDelay.fiveMinutes);
      _prepared = null;
      _secretWords.set(null);
      _connect.set(const ConnectIdle());
      _channels.showing = false;
      _bootFailure = null;
      _boot.set(CoreBoot.setup);
      _views();
      return const Ok(null);
    } on VaultException {
      await _bootError(VaultFailure.resetFailed);
      return const Err(IlchonFailure.resetFailed);
    }
  });

  Future<void> _unsubscribeNetwork() async {
    final subscriptions = _networkSubscriptions;
    _networkSubscriptions = null;
    if (subscriptions == null) return;
    for (final sub in subscriptions) {
      await sub.cancel();
    }
  }

  /// Drains the mailbox, stops transport and disposes this instance without wiping storage.
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    _activation?.identityTimer?.cancel();
    _activation = null;
    _timer?.cancel();
    await _tail;
    _channels.clearRuntime();
    await _lockSubscription?.cancel();
    await _unsubscribeNetwork();
    await _gate.activeNetwork?.stop();
    _session?.close();
    _lockSession?.dispose();
    _secretWords.set(null);
    _state.data = {};
    _state.kv = null;
    for (final view in <CoreView<Object?>>[
      _boot,
      _me,
      _contacts,
      _myOffer,
      _contactOffers,
      _audience,
      _defaultAudience,
      _offerSendState,
      _connect,
      _secretWords,
      _openRelays,
      _relockDelay,
      _backupStatus,
      ..._tradeViews.values,
    ]) {
      await view.close();
    }
  }

  void _views() {
    if (_disposed) return;
    final id = _state.record('id:record');
    _me.set(id == null ? null : MeView(pubkey: PeerId(_state.me), npub: _npub(_state.me)));
    final people = [for (final peer in _state.peers) _channels.contact(peer)]
      ..sort((a, b) => b.since.epochMs.compareTo(a.since.epochMs));
    _contacts.set(List.unmodifiable(people));
    final rawMine = _state.record('of:mine');
    final mine = rawMine != null && _state.now - (rawMine['postedAt']! as num) < 604800000 ? rawMine : null;
    final defaultAud = Map<PeerId, bool>.unmodifiable({
      for (final c in people) c.peer: !_state.data.containsKey('of:ex:${c.peer.hex}'),
    });
    _defaultAudience.set(defaultAud);
    _audience.set(
      mine == null
          ? defaultAud
          : Map<PeerId, bool>.unmodifiable({
              for (final c in people)
                c.peer: (_state.data['of:aud:${mine['id']}:${c.peer.hex}'] as Record?)?['state'] == 'active',
            }),
    );
    _myOffer.set(mine == null ? null : MyOfferView(offer: _myNotice(mine), postedAt: instant(mine['postedAt'])));
    final received = <ContactOfferView>[];
    for (final peer in _state.peers) {
      final incoming = _state.record('of:in:$peer');
      if (incoming?['state'] == 'shown' &&
          incoming?['room'] == _state.room(peer) &&
          _state.now - (incoming!['receivedAt']! as num) <= 608400000) {
        received.add(
          ContactOfferView(
            peer: PeerId(peer),
            offer: noticeFrom(incoming['notice']! as Record),
            receivedAt: instant(incoming['receivedAt']),
          ),
        );
      }
    }
    received.sort((a, b) {
      final cmp = b.receivedAt.epochMs.compareTo(a.receivedAt.epochMs);
      return cmp != 0 ? cmp : a.peer.hex.compareTo(b.peer.hex);
    });
    _contactOffers.set(List.unmodifiable(received));
    final pending = _offers.pendingRooms;
    _offerSendState.set(pending == 0 ? const OfferSent() : OfferSending(pending));
    for (final entry in _tradeViews.entries) {
      entry.value.set(_trade(entry.key.hex));
    }
    _openRelays.set(_ready ? _network.status.myOpen : 0);
  }

  OfferNotice _myNotice(Record mine) => noticeFrom({
    'id': mine['id'],
    'n': _state.data['of:seq'] ?? 1,
    'side': mine['side'],
    'currency': mine['currency'],
    if (mine['quoteCurrency'] != null) 'quoteCurrency': mine['quoteCurrency'],
    'amountMinor': mine['amountMinor'],
    'feePct': mine['premium'],
    'methods': mine['methods'],
    'createdAt': mine['createdAt'],
  });
  TradeView? _trade(String peer) {
    if (!_state.live(peer)) return null;
    final incoming = _state.record('of:in:$peer');
    final rawMine = _state.record('of:mine');
    final mine = rawMine != null && _state.now - (rawMine['postedAt']! as num) < 604800000 ? rawMine : null;
    final basis = _trades.basis(peer);
    final history = _state.history(peer);
    final selected = basis == null
        ? null
        : basis.owner == 'me'
        ? _myNotice(basis.offer)
        : noticeFrom(basis.offer);
    final direction = selected == null
        ? null
        : basis!.owner == 'me'
        ? selected.side
        : selected.side == Side.buy
        ? Side.sell
        : Side.buy;
    final paymentAvailable = basis != null && _gate.paymentBasisAvailable(peer, basis);
    final activeIncoming =
        incoming?['state'] == 'shown' &&
        incoming?['room'] == _state.room(peer) &&
        _state.now - (incoming!['receivedAt']! as num) <= 608400000;
    return TradeView(
      peer: _channels.contact(peer),
      entries: List.unmodifiable([
        for (final e in history)
          if (e['kind'] == 'text')
            ChatLine(
              id: e['id']! as String,
              at: instant(e['at']),
              mine: e['mine']! as bool,
              text: e['text']! as String,
              delivery: e['mine'] == true ? Delivery.values.byName(e['status'] as String? ?? 'failed') : null,
            )
          else if (e['kind'] == 'done')
            () {
              final parsed = parseStoredUnitCurrency(e['currency'], e['quoteCurrency'])!;
              return DoneLine(
                id: e['id']! as String,
                at: instant(e['at']),
                mine: e['mine']! as bool,
                amount: Money.fromMinor((e['amountMinor']! as num).toInt())!,
                currency: parsed.currency,
                unit: parsed.unit,
                isForCurrentTrade:
                    basis != null &&
                    e[e['mine'] == true ? 'offerId' : 'basisOfferId'] == basis.id &&
                    e['currency'] == basis.offer['currency'] &&
                    (e['quoteCurrency'] as String?) == (basis.offer['quoteCurrency'] as String?),
              );
            }(),
      ]),
      theirOffer: activeIncoming ? noticeFrom(incoming['notice']! as Record) : null,
      myOffer: mine == null ? null : _myNotice(mine),
      basis: selected == null ? null : (offer: selected, mySide: direction!, paymentAvailable: paymentAvailable),
      paymentCard: paymentAvailable ? _paymentCard(history, basis, selected!, mine: direction == Side.buy) : null,
    );
  }

  ({String lineId, int part})? _paymentCard(
    List<Record> history,
    ({String id, String owner, Record offer}) basis,
    OfferNotice offer, {
    required bool mine,
  }) {
    final offerCurrency = storedCurrencyCode(offer.unit, offer.currency);
    final offerQuote = storedQuoteCurrencyCode(offer.unit, offer.currency);
    final start = history.lastIndexWhere(
      (e) =>
          e['offerId'] == basis.id &&
          (e['kind'] == 'offerRef' && e['owner'] == basis.owner ||
              e['kind'] == 'done' &&
                  e['mine'] == true &&
                  e['currency'] == offerCurrency &&
                  (e['quoteCurrency'] as String?) == offerQuote),
    );
    final olderRequests = <String>{};
    ({String lineId, int part})? latest;
    for (final (index, entry) in history.indexed) {
      if (entry['kind'] != 'text' || entry['mine'] != mine || mine && entry['status'] == 'failed') continue;
      for (final (part, token) in splitPaymentText(entry['text']! as String).indexed) {
        final request = token.request;
        if (request == null) continue;
        if (index <= start) {
          olderRequests.add(request.id);
        } else if (!olderRequests.contains(request.id)) {
          final method = request is LightningPaymentRequest ? PayMethod.lightning : PayMethod.onchain;
          latest = offer.methods.contains(method) ? (lineId: entry['id']! as String, part: part) : null;
        }
      }
    }
    return latest;
  }
}

IlchonFailure _vaultFailure(VaultFailure failure) => switch (failure) {
  VaultFailure.wrongPin => IlchonFailure.wrongPin,
  VaultFailure.pinWait => IlchonFailure.pinWait,
  _ => IlchonFailure.notSaved,
};

VaultFailure _storageFailure(StorageFailure failure) => switch (failure) {
  StorageFailure.damaged => VaultFailure.storageDamaged,
  StorageFailure.quota => VaultFailure.storageQuota,
  _ => VaultFailure.storageUnavailable,
};

String _npub(String hex) {
  const chars = 'qpzry9x8gf2tvdw0s3jn54khce6mua7l';
  final words = <int>[];
  var bits = 0;
  var acc = 0;
  for (var i = 0; i < hex.length; i += 2) {
    acc = ((acc << 8) | int.parse(hex.substring(i, i + 2), radix: 16)) & 0xffff;
    bits += 8;
    while (bits >= 5) {
      bits -= 5;
      words.add((acc >> bits) & 31);
    }
  }
  if (bits > 0) words.add((acc << (5 - bits)) & 31);
  var chk = 1;
  const generators = [0x3b6a57b2, 0x26508e6d, 0x1ea119fa, 0x3d4233dd, 0x2a1462b3];
  final hrp = 'npub'.codeUnits;
  for (final value in [...hrp.map((v) => v >> 5), 0, ...hrp.map((v) => v & 31), ...words, 0, 0, 0, 0, 0, 0]) {
    final top = chk >> 25;
    chk = ((chk & 0x1ffffff) << 5) ^ value;
    for (var i = 0; i < 5; i++) {
      if (((top >> i) & 1) != 0) chk ^= generators[i];
    }
  }
  chk ^= 1;
  return 'npub1${[...words, for (var i = 0; i < 6; i++) (chk >> (5 * (5 - i))) & 31].map((v) => chars[v]).join()}';
}
