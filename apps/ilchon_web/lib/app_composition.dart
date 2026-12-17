import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:ilchon_core/ilchon_core.dart' hide BuildKind;
import 'package:ilchon_features/ilchon_features.dart';
import 'package:ilchon_features/shell/install/storage_persistence.dart';

import 'adapters/deploy_profile.dart';
import 'adapters/mdk_support_log.dart';
import 'adapters/push_web_noop.dart';
import 'build_kind.dart';

/// The platform ports available after the profile gate and core_js initialization.
/// The record-store factory receives null for the temporary recovery store.
typedef AppPorts = ({
  ProfileVault vault,
  ProfileStorageFormat? storageFormat,
  PrivateRecordStore Function(PeerId? peer) recordStoreFor,
  Clock clock,
  Entropy entropy,
  IdentityDerivation derivation,
  PageConditions Function() page,
  bool Function() lockHeld,
  HistoryPort history,
  ActivationClock activation,
  QrEncode qrEncode,
  ValueListenable<bool>? online,
});

/// The core, backup lookup and rates used by a development or test build.
typedef DemoPorts = ({IlchonCore core, BackupSearch backupSearch, ReferenceRates rates});

/// Composes the shell once the platform is ready, or returns its startup failure screen.
Future<Widget> composeIlchon(
  BuildKind buildKind, {
  required Future<Result<AppPorts, Widget>> Function() open,
  required VoidCallback reloadPage,
  HttpPort? http,
  PushPort? push,
  DeployNetworkFactory? networkForIdentity,
  Future<void> Function()? prepareNetwork,
  StoragePersistence? storagePersistence,
  MdkSupportLog? supportLog,
  DemoPorts Function(Clock)? demoForClock,
  void Function(LockSession, RealCore?)? onLockReady,
  ScreenTable Function(NavDispatch dispatch, Clock clock)? screens,
  IlchonThemeController? themeController,
  BackupFileTransfer? backupFileTransfer,
}) async {
  final deploy = buildKind == BuildKind.deploy;
  StartFailedApp engineFailure(String reason) => _engineFailure(reason, reloadPage, themeController);
  StartFailedApp storageFailure(VaultFailure reason, AppPorts ports) =>
      _storageFailure(reason, ports, reloadPage, themeController);
  if (deploy && networkForIdentity == null) return engineFailure('messagingNetworkUnavailable');
  final opened = await open();
  if (opened case Err(:final error)) return error;
  final ports = (opened as Ok<AppPorts, Widget>).value;
  final vault = ports.vault;
  final clock = ports.clock;
  final profile = deploy
      ? DeployProfile(
          vault: vault,
          clock: clock,
          entropy: ports.entropy,
          derivation: ports.derivation,
          networkForIdentity: networkForIdentity!,
          recordStoreFor: ports.recordStoreFor,
          lockHeld: ports.lockHeld,
          storageFormat: ports.storageFormat,
          storagePersistence: storagePersistence,
          supportLog: supportLog,
        )
      : null;
  final LockSession lock;
  try {
    lock = await LockSession.open(vault: profile ?? vault, clock: clock, page: ports.page);
  } on VaultException catch (e) {
    await profile?.core.dispose();
    return storageFailure(e.failure, ports);
  }
  final core = profile?.core;
  if (core != null) {
    final started = await core.start(lockHeld: ports.lockHeld());
    if (started is Err || !ports.lockHeld()) {
      final reason = core.bootFailure;
      lock.dispose();
      await core.dispose();
      if (ports.lockHeld() && reason != null) return storageFailure(reason, ports);
      return engineFailure(ports.lockHeld() ? 'realCoreStart' : 'lockLost');
    }
  }
  onLockReady?.call(lock, core);
  final demo = deploy ? null : demoForClock!(clock);
  final flow = SetupFlow(
    entropy: ports.entropy,
    derivation: ports.derivation,
    lock: lock,
    clock: clock,
    backupSearch: profile ?? demo!.backupSearch,
  );

  final history = ports.history;
  final controller = NavController(history: history, activation: ports.activation, clock: clock);
  controller.boot(serial: history.serial, token: null, place: const MemoPlace(), hasIdentity: lock.state is! NoVault);

  void dispatch(NavEvent event) => switch (event) {
    TapOpen(:final kind) => controller.open(kind),
    Close(:final kind) => controller.close(kind),
    TabSelect(:final tab) => controller.selectTab(tab),
    SetupDone() => controller.setupDone(),
    _ => throw StateError('screens send no ${event.runtimeType}'),
  };

  final shellCore = core ?? demo!.core;
  _followRelockDelay(lock, shellCore);
  final shellScreens = screens?.call(dispatch, clock) ?? appScreens(dispatch);
  final reloading = reloadWhenVaultCloses(lock, reloadPage);
  IlchonShell buildShell(ValueListenable<ReferenceRates>? rates, [VoidCallback? onRefreshRates]) => IlchonShell(
    flow: flow,
    lock: lock,
    clock: clock,
    controller: controller,
    screens: shellScreens,
    history: history,
    reloading: reloading,
    core: shellCore,
    rates: demo?.rates ?? const ReferenceRates.none(),
    ratesListenable: rates,
    onRefreshRates: onRefreshRates,
    qrEncode: ports.qrEncode,
    online: ports.online,
    themeController: themeController,
    locale: const Locale('ko'),
    backupFileTransfer: demo == null ? backupFileTransfer : null,
  );
  if (core == null) return buildShell(null);
  final deployShell = _DeployShell(
    key: ObjectKey(core),
    core: core,
    lock: lock,
    controller: controller,
    clock: clock,
    reloadPage: reloadPage,
    failureScreen: (reason) => storageFailure(reason, ports),
    themeController: themeController,
    http: http,
    push: push ?? const UnsupportedPushWeb(),
    buildShell: buildShell,
  );
  if (prepareNetwork == null) return deployShell;

  final ready = Future.sync(prepareNetwork).then((_) => true, onError: (Object _, StackTrace _) => false);
  return FutureBuilder<bool>(
    future: ready,
    builder: (_, load) => load.data == false
        ? Semantics(
            identifier: 'mdk-load-failed',
            child: StartFailedApp(
              failure: StartFailure.engine,
              log: 'MDK_LOAD_FAILED',
              onReload: reloadPage,
              themeController: themeController,
            ),
          )
        : deployShell,
  );
}

StartFailedApp _storageFailure(
  VaultFailure reason,
  AppPorts ports,
  VoidCallback reloadPage,
  IlchonThemeController? themeController,
) => StartFailedApp(
  failure: switch (reason) {
    VaultFailure.storageFormat => StartFailure.storeNewer,
    VaultFailure.replaced => StartFailure.replaced,
    VaultFailure.corrupt || VaultFailure.storageDamaged => StartFailure.storageDamaged,
    VaultFailure.storageQuota => StartFailure.storageQuota,
    _ => StartFailure.storage,
  },
  log: 'start-failure: ${reason.code}',
  onReload: reloadPage,
  onReset: () async {
    if (!ports.lockHeld()) throw const VaultException(VaultFailure.resetFailed);
    await ports.vault.wipe();
    reloadPage();
  },
  themeController: themeController,
  locale: const Locale('ko'),
);

/// Keeps the shell's lock delay on the saved setting; the lock subscription ends with [lock].
void _followRelockDelay(LockSession lock, IlchonCore core) {
  final delay = core.watchRelockDelay();
  lock.lockAfter = delay.current.duration;
  final changes = delay.changes.listen((next) => lock.lockAfter = next.duration);
  lock.changes.listen(null, onDone: () => unawaited(changes.cancel()));
}

StartFailedApp _engineFailure(String reason, VoidCallback reloadPage, IlchonThemeController? themeController) =>
    StartFailedApp(
      failure: StartFailure.engine,
      log: 'start-failure: $reason',
      onReload: reloadPage,
      themeController: themeController,
      locale: const Locale('ko'),
    );

final class _DeployShell extends StatefulWidget {
  const _DeployShell({
    super.key,
    required this.core,
    required this.lock,
    required this.controller,
    required this.clock,
    required this.reloadPage,
    required this.failureScreen,
    required this.themeController,
    required this.http,
    required this.push,
    required this.buildShell,
  });

  final RealCore core;
  final LockSession lock;
  final NavController controller;
  final Clock clock;
  final VoidCallback reloadPage;
  final StartFailedApp Function(VaultFailure) failureScreen;
  final IlchonThemeController? themeController;
  final HttpPort? http;
  final PushPort push;
  final IlchonShell Function(ValueListenable<ReferenceRates>, [VoidCallback? onRefreshRates]) buildShell;

  @override
  State<_DeployShell> createState() => _DeployShellState();
}

final class _DeployShellState extends State<_DeployShell> {
  static const _refreshInterval = Duration(milliseconds: 60000);
  // RateBook keeps a quote through 600,000 ms. Recheck at the first millisecond after that boundary.
  static const _expiryCheckDelay = Duration(milliseconds: 600001);

  late final StreamSubscription<CoreBoot> _boot;
  StreamSubscription<String>? _wakeups;
  final _expiryChecks = <Cancelable>{};
  Cancelable? _refreshTimer;
  var _book = RealCore.initialRates;
  final _rates = ValueNotifier<ReferenceRates>(const ReferenceRates.none());
  int _inFlightRates = 0;
  bool get _loadingRates => _inFlightRates > 0;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _boot = widget.core.boot.changes.listen((boot) {
      if (boot == CoreBoot.locked || boot == CoreBoot.setup) widget.lock.lock();
      if (boot == CoreBoot.error && !_failed) {
        _cancelRates();
        unawaited(widget.core.dispose());
        setState(() => _failed = true);
      }
    });
    if (widget.push.support != PushSupport.unsupported) {
      _wakeups = widget.push.wakeups.listen((_) {});
    }
    if (widget.http case final http?) _refresh(http);
  }

  void _refresh(HttpPort http) {
    _refreshTimer?.cancel();
    final now = widget.clock.now();
    final (book, requests) = _book.refresh(now);
    _book = book;
    if (requests.isNotEmpty) {
      _inFlightRates++;
      _publish(now);
      unawaited(
        Future.wait(
          requests.map((first) async {
            var request = first;
            while (true) {
              final body = await _tickerBody(
                http,
                request.url,
                const Duration(seconds: 6),
                request.omitCredentials,
                request.refuseRedirect,
              );
              if (!mounted || _failed) return;
              final now = widget.clock.now();
              final (answered, retry) = _book.answered(request, body, now);
              _book = answered;
              _publish(now);
              if (body != null) _scheduleExpiryCheck();
              if (retry == null) return;
              request = retry;
            }
          }),
        ).whenComplete(() {
          if (_inFlightRates > 0) _inFlightRates--;
          if (mounted && !_failed) _publish(widget.clock.now());
        }),
      );
    } else {
      _publish(now);
    }
    _refreshTimer = widget.clock.after(_refreshInterval, () => _refresh(http));
  }

  void _scheduleExpiryCheck() {
    late final Cancelable check;
    check = widget.clock.after(_expiryCheckDelay, () {
      _expiryChecks.remove(check);
      _publish(widget.clock.now());
    });
    _expiryChecks.add(check);
  }

  Future<String?> _tickerBody(
    HttpPort http,
    String url,
    Duration timeout,
    bool omitCredentials,
    bool refuseRedirect,
  ) async {
    try {
      final response = await http.get(
        Uri.parse(url),
        timeout: timeout,
        maxBytes: null,
        omitCredentials: omitCredentials,
        refuseRedirect: refuseRedirect,
      );
      final status = response.status;
      final body = response.body;
      if (status == null ||
          status < 200 ||
          status >= 300 ||
          body == null ||
          response.redirectRefused ||
          response.tooLarge ||
          response.timedOut) {
        return null;
      }
      return utf8.decode(body);
    } on Exception {
      return null;
    }
  }

  void _publish(Instant now) {
    final prices = _book.pricesAt(now);
    final snapshots = {
      for (final c in const [Currency.krw, Currency.usd]) c: _snapshotFor(c, now),
    };
    final next = ReferenceRates(
      Map.unmodifiable(prices),
      snapshots: Map.unmodifiable(snapshots),
      loading: _loadingRates,
    );
    if (!mapEquals(_rates.value.perBitcoin, next.perBitcoin) ||
        !mapEquals(_rates.value.snapshots, next.snapshots) ||
        _rates.value.loading != next.loading) {
      _rates.value = next;
    }
  }

  RateSnapshot _snapshotFor(Currency currency, Instant now) {
    final snap = _book.snapshotAt(currency, now);
    if (snap.freshness == RateFreshness.unavailable && _loadingRates) {
      return const RateSnapshot(freshness: RateFreshness.loading);
    }
    return snap;
  }

  void _cancelRates() {
    _refreshTimer?.cancel();
    for (final check in _expiryChecks) {
      check.cancel();
    }
    _expiryChecks.clear();
  }

  @override
  Widget build(BuildContext context) => switch ((_failed, widget.core.bootFailure)) {
    (false, _) => widget.buildShell(
      _rates,
      widget.http == null
          ? null
          : () {
              _refreshTimer?.cancel();
              _refresh(widget.http!);
            },
    ),
    (true, final failure?) => widget.failureScreen(failure),
    (true, null) => _engineFailure('realCoreStart', widget.reloadPage, widget.themeController),
  };

  @override
  void dispose() {
    unawaited(_boot.cancel());
    if (_wakeups case final wakeups?) unawaited(wakeups.cancel());
    _cancelRates();
    _rates.dispose();
    widget.lock.dispose();
    widget.controller.dispose();
    unawaited(widget.core.dispose());
    super.dispose();
  }
}
