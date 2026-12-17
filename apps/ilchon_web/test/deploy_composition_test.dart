import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ilchon_core/ilchon_core.dart' hide BuildKind;
import 'package:ilchon_core/ilchon_core.dart' as storage show BuildKind;
import 'package:ilchon_features/ilchon_features.dart';
import 'package:ilchon_features/shell/install/storage_persistence.dart';
import 'package:ilchon_marmot_host/ilchon_marmot_host.dart' show HostDiagnostic, HostMeasurement, HostObserver;
import 'package:ilchon_testkit/ilchon_testkit.dart';
import 'package:ilchon_web/adapters/mdk_support_log.dart';
import 'package:ilchon_web/app_composition.dart';
import 'package:ilchon_web/build_kind.dart';
import 'package:ilchon_web/demo/demo_core.dart';
import 'package:ilchon_web/demo/demo_rates.dart';

final _l10n = lookupIlchonLocalizations(const Locale('ko'));
const _upbit = 'api.upbit.com';
const _bithumb = 'api.bithumb.com';
const _binance = 'data-api.binance.vision';
const _coinbase = 'api.coinbase.com';
const _kraken = 'api.kraken.com';

final class _GrantedPersistence implements StoragePersistence {
  @override
  Future<bool> persisted() async => false;

  @override
  Future<bool> persist() async => true;
}

final class _RatesHttp implements HttpPort {
  final hosts = <String>[];
  final responses = <String, String>{};

  @override
  Future<HttpResult> get(
    Uri url, {
    required Duration timeout,
    required int? maxBytes,
    required bool omitCredentials,
    required bool refuseRedirect,
  }) async {
    hosts.add(url.host);
    final body = responses[url.host];
    return HttpResult(
      status: body == null ? 503 : 200,
      body: body == null ? null : Uint8List.fromList(utf8.encode(body)),
      redirectRefused: false,
      tooLarge: false,
      timedOut: false,
    );
  }
}

const _pin = '482915';
const _words = 'abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon about';
const _contactWords = 'legal winner thank year wave sausage worth useful legal winner thank yellow';

final class _History implements HistoryPort {
  final List<String?> _entries = [null];
  void Function({required int serial, required String? token})? onPopState;

  @override
  int serial = 0;

  @override
  void push(String token) {
    _entries.removeRange(serial + 1, _entries.length);
    _entries.add(token);
    serial++;
  }

  @override
  void replace(String? token) => _entries[serial] = token;

  @override
  void back() {
    if (serial == 0) return;
    serial--;
    onPopState?.call(serial: serial, token: _entries[serial]);
  }
}

final class _Activation implements ActivationClock {
  _Activation(this.clock);

  final Clock clock;

  @override
  Instant get lastActivation => clock.now();
}

final class _WidgetTestNetwork implements MessagingNetwork {
  _WidgetTestNetwork(this._network, this._roomRepair, this._invitePublication, this._beforePendingOutbox);

  final MemoryMessagingNetwork _network;
  final Future<void>? _roomRepair;
  Future<void> Function()? _invitePublication;
  final Future<void>? Function(RoomId) _beforePendingOutbox;

  // The relay's broadcast subscriptions cancel synchronously but return a Future
  // from the Dart root zone. Complete cancellation in the widget test's zone.
  Stream<T> _events<T>(Stream<T> source) => Stream<T>.multi((controller) {
    final subscription = source.listen(
      controller.addSync,
      onError: controller.addErrorSync,
      onDone: controller.closeSync,
    );
    controller.onCancel = () {
      unawaited(subscription.cancel());
      return Future<void>.value();
    };
  }, isBroadcast: true);

  @override
  Stream<NetworkStatus> get statusChanges => _events(_network.statusChanges);
  @override
  Stream<RoomId> get healthChanges => _events(_network.healthChanges);
  @override
  Stream<void> get myInviteRefChanges => _events(_network.myInviteRefChanges);
  @override
  Stream<RoomInvite> get invites => _events(_network.invites);
  @override
  Stream<SendUpdate> get sendUpdates => _events(_network.sendUpdates);

  @override
  Future<Result<void, NetFailure>> start({
    required bool lockHeld,
    Set<PeerId> recallBeforePublish = const {},
    Set<RoomId> recallRoomsBeforePublish = const {},
  }) => _network.start(
    lockHeld: lockHeld,
    recallBeforePublish: recallBeforePublish,
    recallRoomsBeforePublish: recallRoomsBeforePublish,
  );
  @override
  Future<void> stop() => _network.stop();
  @override
  NetworkStatus get status => _network.status;
  @override
  RoomHealth health(RoomId room) => _network.health(room);
  @override
  Future<Result<void, NetFailure>> retryParked(RoomId room) => _network.retryParked(room);
  @override
  InviteRef? get myInviteRef => _network.myInviteRef;
  @override
  Future<void> ensureMyInviteRefPublished(PeerPayloadToken token) async {
    try {
      await _invitePublication?.call();
    } catch (_) {
      _invitePublication = null;
      rethrow;
    }
    await _network.ensureMyInviteRefPublished(token);
  }

  @override
  Future<bool> identityUsedElsewhere({required Instant since}) => _network.identityUsedElsewhere(since: since);
  @override
  Future<Result<RoomId, NetFailure>> openRoomWith(
    PeerId peer,
    RoomOpTicket ticket, {
    InviteRef? onlyRef,
    RoomTag? tag,
  }) async {
    await _roomRepair;
    return _network.openRoomWith(peer, ticket, onlyRef: onlyRef, tag: tag);
  }

  @override
  Future<RoomTag?> peekInviteTag(InviteId id) => _network.peekInviteTag(id);
  @override
  Future<Result<RoomId, NetFailure>> accept(InviteId id, RoomOpTicket ticket) => _network.accept(id, ticket);
  @override
  Future<void> ignore(InviteId id, RoomOpTicket ticket) => _network.ignore(id, ticket);
  @override
  Future<Result<SendReceipt, NetFailure>> send(
    RoomId room,
    PeerPayload content,
    OutboxKey key, {
    required int kind,
    required List<List<String>> tags,
    required int createdAtS,
  }) => _network.send(room, content, key, kind: kind, tags: tags, createdAtS: createdAtS);
  @override
  Future<SendReceipt?> lookupReceipt(OutboxKey key) => _network.lookupReceipt(key);
  @override
  Future<void> dropResend(SendReceipt receipt) => _network.dropResend(receipt);
  @override
  Future<Set<OutboxKey>> recall(RoomId room, Set<OutboxKey> keys, {bool allNonHello = false}) =>
      _network.recall(room, keys, allNonHello: allNonHello);
  @override
  Future<Set<OutboxKey>> pendingOutbox(RoomId room) async {
    final wait = _beforePendingOutbox(room);
    if (wait != null) await wait;
    return _network.pendingOutbox(room);
  }

  @override
  void attachInbox(Future<void> Function(InboundMessage) consumer) => _network.attachInbox(consumer);
  @override
  Future<List<RoomEntry>> rooms() => _network.rooms();
  @override
  Future<void> forget(RoomId room, RoomOpTicket ticket) => _network.forget(room, ticket);
  @override
  bool peerJoined(RoomId room) => _network.peerJoined(room);
}

final class _ReplacedVault implements ProfileVault {
  @override
  Future<VaultStatus?> status() async => throw const VaultException(VaultFailure.replaced);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final class _Platform {
  final clock = VirtualClock(const Instant(1790000000000));
  final derivation = FakeIdentityDerivation();
  late final vault = MemoryProfileVault(clock);
  late final relay = MemoryRelay(clock);
  final networkPeers = <PeerId>[];
  final encodedQr = <String>[];
  ProfileStorageFormat? storageFormat;
  Future<void>? roomRepair;
  Future<void> Function()? invitePublication;
  Future<void>? Function(RoomId)? beforePendingOutbox;
  int reloads = 0;

  Future<Result<AppPorts, Widget>> open() async => Ok((
    vault: vault,
    storageFormat: storageFormat,
    recordStoreFor: (peer) => relay.records(peer ?? PeerId(List.filled(64, '0').join())),
    clock: clock,
    entropy: SeededEntropy('deploy-composition'),
    derivation: derivation,
    page: () => (hidden: false, focused: true, blurCovers: false),
    lockHeld: () => true,
    history: _History(),
    activation: _Activation(clock),
    qrEncode: (text) {
      encodedQr.add(text);
      return const [
        [true],
      ];
    },
    online: null,
  ));

  MessagingNetwork networkFor(PeerId peer, VaultSession? Function() session) {
    networkPeers.add(peer);
    return _WidgetTestNetwork(
      relay.endpoint(peer),
      roomRepair,
      invitePublication,
      (room) => beforePendingOutbox?.call(room),
    );
  }

  Future<Widget> app() => composeIlchon(
    BuildKind.deploy,
    open: open,
    reloadPage: () => reloads++,
    networkForIdentity: networkFor,
    demoForClock: (_) => throw StateError('unexpected demo startup'),
  );

  Future<RealCore> addContact(RealCore core) async {
    final pubkey = PeerId((await derivation.pubkeyOf(_words) as Ok<String, IdentityFailure>).value);
    final other = RealCore(
      vault: MemoryProfileVault(clock),
      network: relay.endpoint(pubkey),
      records: relay.records(pubkey),
      clock: clock,
      entropy: SeededEntropy('deploy-contact'),
      identityDerivation: derivation,
    );
    expect(await other.start(lockHeld: true), const Ok<void, IlchonFailure>(null));
    expect(await other.createIdentityFromWords(_words, pin: _pin), const Ok<void, CoreFailure>(null));
    await core.startConnect();
    await other.startConnect();
    final mine = (core.connect.current as ConnectShowing).payload;
    final theirs = (other.connect.current as ConnectShowing).payload;
    await core.submitScan(theirs);
    await other.submitScan(mine);
    await deliverUntil(core, other, () => core.contacts.current.isNotEmpty && other.contacts.current.isNotEmpty);
    expect(core.contacts.current.single.peer, pubkey);
    return other;
  }

  Future<void> deliverUntil(RealCore core, RealCore other, bool Function() done) async {
    for (var pass = 0; pass < 15 && !done(); pass++) {
      await clock.pump();
      await relay.flush();
      await core.idle;
      await other.idle;
    }
  }
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _tapText(WidgetTester tester, String text) => _tap(tester, find.text(text).last);

/// Taps a home hub switch or action label; the hub sits above the tab content.
Future<void> _tapHub(WidgetTester tester, String label) => _tap(tester, find.text(label).first);

Future<void> _openSettings(WidgetTester tester) => _tap(tester, find.bySemanticsLabel(_l10n.homeActionSettings));

/// Taps [pin] on the keypad, which sits below any other text with the same digit; the sixth digit sends it.
Future<void> _typePin(WidgetTester tester, String pin) async {
  for (final digit in pin.split('')) {
    await tester.tap(find.text(digit).last);
    await tester.pump();
  }
}

/// Enters the new PIN on both setup steps; the second entry sends it.
Future<void> _enterSetupPin(WidgetTester tester) async {
  await _typePin(tester, _pin);
  await tester.pumpAndSettle();
  await _typePin(tester, _pin);
}

Future<void> _finishSetup(WidgetTester tester) async {
  await _enterSetupPin(tester);
  await tester.pumpAndSettle();
}

Future<void> _unlock(WidgetTester tester, String pin) async {
  await _typePin(tester, pin);
  await tester.pumpAndSettle();
}

void main() {
  // These tests read the Korean copy; the test device is en-US by default.
  setUp(() {
    final dispatcher = TestWidgetsFlutterBinding.ensureInitialized().platformDispatcher;
    dispatcher.localesTestValue = const [Locale('ko')];
    addTearDown(dispatcher.clearLocalesTestValue);
  });
  testWidgets('a future storage format stops before PIN and preserves the profile', (tester) async {
    final platform = _Platform();
    final lock = MemoryLockStore(platform.vault.kv)..seedSchema(encodeRecord('meta:schema', 2));
    platform.storageFormat = ProfileStorageFormat(
      lock: lock,
      config: const BootConfig(build: storage.BuildKind.deploy),
    );
    (await platform.vault.create(_pin, initial: const [])).close();

    await tester.pumpWidget(await platform.app());
    await tester.pumpAndSettle();

    expect(find.text(_l10n.shellStoreNewerTitle), findsOneWidget);
    expect(find.byType(IlchonShell), findsNothing);
    expect(platform.vault.kv.wipeCalls, 0);
    expect(platform.vault.countedTries, 0);
    expect(platform.networkPeers, isEmpty);
    expect(lock.schema, encodeRecord('meta:schema', 2));
  });

  testWidgets('a profile replaced in another tab shows the replaced notice', (tester) async {
    final platform = _Platform();
    final opened = (await platform.open() as Ok<AppPorts, Widget>).value;
    final app = await composeIlchon(
      BuildKind.deploy,
      open: () async => Ok((
        vault: _ReplacedVault(),
        storageFormat: opened.storageFormat,
        recordStoreFor: opened.recordStoreFor,
        clock: opened.clock,
        entropy: opened.entropy,
        derivation: opened.derivation,
        page: opened.page,
        lockHeld: opened.lockHeld,
        history: opened.history,
        activation: opened.activation,
        qrEncode: opened.qrEncode,
        online: null,
      )),
      reloadPage: () {},
      networkForIdentity: platform.networkFor,
    );
    await tester.pumpWidget(app);
    await tester.pumpAndSettle();

    expect(find.text(_l10n.shellReplacedTitle), findsOneWidget);
    expect(find.byType(IlchonShell), findsNothing);
  });

  testWidgets('the screen lock waits for the saved relock delay and follows its changes', (tester) async {
    final platform = _Platform();
    final core = DemoCore(platform.clock);
    await core.setRelockDelay(RelockDelay.fifteenMinutes);
    LockSession? lock;
    final app = await composeIlchon(
      BuildKind.dev,
      open: platform.open,
      reloadPage: () {},
      demoForClock: (_) => (core: core, backupSearch: DemoBackupSearch(), rates: demoRates),
      onLockReady: (ready, _) => lock = ready,
    );
    await tester.pumpWidget(app);
    await tester.pumpAndSettle();

    expect(lock!.lockAfter, const Duration(minutes: 15));
    await core.setRelockDelay(RelockDelay.thirtyMinutes);
    expect(lock!.lockAfter, const Duration(minutes: 30));
  });

  testWidgets('new identity returns and handles a command during invite publication', (tester) async {
    final platform = _Platform();
    final publishing = Completer<void>();
    final release = Completer<void>();
    platform.invitePublication = () {
      if (!publishing.isCompleted) publishing.complete();
      return release.future;
    };
    await tester.pumpWidget(await platform.app());
    await tester.pumpAndSettle();
    final core = tester.widget<IlchonShell>(find.byType(IlchonShell)).core! as RealCore;
    expect(await core.prepareIdentity(), isA<Ok<List<String>, CoreFailure>>());

    Result<void, CoreFailure>? installed;
    Result<void, IlchonFailure>? opened;
    final installing = core.createIdentity(pin: _pin).then((result) => installed = result);
    Future<void>? opening;
    try {
      await tester.pumpAndSettle();
      expect(publishing.isCompleted, isTrue);
      final network = platform.relay.endpoint(platform.networkPeers.single);
      expect(network.myInviteRef, isNull);
      opening = core.startConnect().then((result) => opened = result);
      await tester.pumpAndSettle();
      expect(installed, const Ok<void, CoreFailure>(null));
      expect(opened, const Ok<void, IlchonFailure>(null));
      expect(core.connect.current, isA<ConnectIdle>());
    } finally {
      release.complete();
      await tester.pumpAndSettle();
      await installing;
      await opening;
    }
    expect(platform.relay.endpoint(platform.networkPeers.single).myInviteRef, isNotNull);
    expect(core.connect.current, isA<ConnectShowing>());
  });

  testWidgets('deploy without a messaging factory shows start failure before opening platform ports', (tester) async {
    final app = await composeIlchon(
      BuildKind.deploy,
      open: () async => throw StateError('unexpected platform startup'),
      reloadPage: () {},
    );
    await tester.pumpWidget(app);
    await tester.pumpAndSettle();

    expect(find.byType(StartFailedApp), findsOneWidget);
    expect(
      find.byWidgetPredicate((w) => w is Text && (w.semanticsLabel ?? w.data) == _l10n.lockErrGeneric),
      findsOneWidget,
    );
    expect(find.byType(IlchonShell), findsNothing);
  });

  testWidgets('rates start after the gate and update the price supplied to screens', (tester) async {
    final platform = _Platform();
    final http = _RatesHttp()
      ..responses[_upbit] = '[{"trade_price":100000000}]'
      ..responses[_binance] = '{"price":"80000"}';
    var gatePassed = false;
    Future<Widget> app() => composeIlchon(
      BuildKind.deploy,
      open: () async => gatePassed
          ? platform.open()
          : const Err(InstallGuidanceApp(kind: InstallScreenKind.iosAddToHome, link: 'https://ilchon.example')),
      reloadPage: () {},
      networkForIdentity: platform.networkFor,
      http: http,
    );
    Map<Currency, double> shellPrices() =>
        tester.widget<IlchonShell>(find.byType(IlchonShell)).ratesListenable!.value.perBitcoin;
    RateSnapshot shellKrwSnapshot() =>
        tester.widget<IlchonShell>(find.byType(IlchonShell)).ratesListenable!.value.snapshotOf(Currency.krw);

    await tester.pumpWidget(await app());
    await platform.clock.advance(const Duration(minutes: 1));
    await tester.pumpAndSettle();
    expect(find.byType(InstallGuidanceApp), findsOneWidget);
    expect(http.hosts, isEmpty);

    gatePassed = true;
    await tester.pumpWidget(await app());
    await tester.pumpAndSettle();
    expect(http.hosts, [_upbit, _binance]);
    expect(shellPrices(), {Currency.krw: 100000000, Currency.usd: 80000});
    expect(shellKrwSnapshot().freshness, RateFreshness.fresh);

    var shellBuilds = 0;
    final previous = debugOnRebuildDirtyWidget;
    debugOnRebuildDirtyWidget = (element, builtOnce) {
      if (element.widget is IlchonShell) shellBuilds++;
      previous?.call(element, builtOnce);
    };
    addTearDown(() => debugOnRebuildDirtyWidget = previous);

    http.responses
      ..clear()
      ..[_bithumb] = '{"data":{"closing_price":"125000000"}}'
      ..[_kraken] = '{"result":{"XXBTZUSD":{"c":["90000","1"]}}}';
    await platform.clock.advance(const Duration(seconds: 59));
    expect(http.hosts, [_upbit, _binance]);
    await platform.clock.advance(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(http.hosts.where([_upbit, _bithumb].contains), [_upbit, _upbit, _bithumb]);
    expect(http.hosts.where([_binance, _coinbase, _kraken].contains), [_binance, _binance, _coinbase, _kraken]);
    expect(shellPrices(), {Currency.krw: 125000000, Currency.usd: 90000});

    http.responses.clear();
    await platform.clock.advance(const Duration(minutes: 10));
    await tester.pumpAndSettle();
    expect(shellPrices(), {Currency.krw: 125000000, Currency.usd: 90000});
    await platform.clock.advance(const Duration(milliseconds: 1));
    await tester.pumpAndSettle();
    expect(shellPrices(), isEmpty);
    expect(shellKrwSnapshot().freshness, RateFreshness.stale);
    expect(shellBuilds, 0);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    final callsOnDispose = http.hosts.length;
    await platform.clock.advance(const Duration(minutes: 1));
    expect(http.hosts.length, callsOnDispose);
  });

  testWidgets('deploy reports unavailable facade assets and reloads only on request', (tester) async {
    final platform = _Platform();
    final app = await composeIlchon(
      BuildKind.deploy,
      open: platform.open,
      reloadPage: () => platform.reloads++,
      networkForIdentity: platform.networkFor,
      prepareNetwork: () async => throw StateError('missing facade asset'),
    );
    await tester.pumpWidget(app);
    await tester.pumpAndSettle();

    expect(find.byType(IlchonShell), findsNothing);
    expect(find.bySemanticsIdentifier('mdk-load-failed'), findsOneWidget);
    expect(tester.widget<StartFailedApp>(find.byType(StartFailedApp)).log, 'MDK_LOAD_FAILED');
    expect(platform.networkPeers, isEmpty);
    expect(platform.reloads, 0);
    await _tapText(tester, _l10n.shellReload);
    expect(platform.reloads, 1);
  });

  testWidgets('deploy support log keeps persistence and coalesces allow-listed MDK diagnostics', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final platform = _Platform();
    final clock = VirtualClock(const Instant(0));
    final supportLog = MdkSupportLog(clock);
    final HostObserver observer = supportLog;
    late RealCore core;
    await tester.pumpWidget(
      await composeIlchon(
        BuildKind.deploy,
        open: platform.open,
        reloadPage: () {},
        networkForIdentity: platform.networkFor,
        storagePersistence: _GrantedPersistence(),
        supportLog: supportLog,
        onLockReady: (_, ready) => core = ready!,
      ),
    );
    await tester.pumpAndSettle();
    await _tapText(tester, _l10n.lockPathNew);
    await _tapText(tester, _l10n.lockWordsSaved);
    await _tapText(tester, _l10n.lockNext);
    await _finishSetup(tester);

    final base = await core.supportLog();
    expect(base, contains('persist=granted\n'));
    observer.diagnostic(HostDiagnostic.openSignatureFailed);
    observer.diagnostic(HostDiagnostic.facadeNotReady);
    observer.measured(const HostMeasurement(snapshotBytes: 100, dbBytes: 100, writeMs: 10, steps: 3));
    expect(await core.supportLog(), base);

    observer.diagnostic(HostDiagnostic.parkedDropped);
    observer.diagnostic(HostDiagnostic.orphanPending);
    observer.diagnostic(HostDiagnostic.storageFull);
    observer.diagnostic(HostDiagnostic.stateCorrupt);
    observer.diagnostic(HostDiagnostic.loadFailed);
    await clock.advance(const Duration(minutes: 9, seconds: 59));
    observer.diagnostic(HostDiagnostic.parkedDropped);
    await clock.advance(const Duration(seconds: 1));
    observer.diagnostic(HostDiagnostic.parkedDropped);

    expect(
      await core.supportLog(),
      '${base}1970-01-01T00:00:00Z  mdk  MDK_PARKED_DROPPED\n'
      '1970-01-01T00:00:00Z  mdk  MDK_ORPHAN_PENDING\n'
      '1970-01-01T00:00:00Z  mdk  MDK_STORAGE_FULL\n'
      '1970-01-01T00:00:00Z  mdk  MDK_STATE_CORRUPT\n'
      '1970-01-01T00:00:00Z  mdk  MDK_LOAD_FAILED\n'
      '1970-01-01T00:10:00Z  mdk  MDK_PARKED_DROPPED\n',
    );
  });

  testWidgets('deploy installs an identity and posts an offer with RealCore', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final platform = _Platform();
    await tester.pumpWidget(await platform.app());
    await tester.pumpAndSettle();

    final shell = tester.widget<IlchonShell>(find.byType(IlchonShell));
    expect(shell.locale, const Locale('ko'));
    (shell.history as _History).onPopState = shell.controller.onPopState;
    expect(shell.core, isA<RealCore>());
    expect(shell.core, isNot(isA<DemoCore>()));
    expect(contactDeletingOf(shell.core!), isNotNull);
    final core = shell.core! as RealCore;
    expect(platform.networkPeers, isEmpty);
    expect(shell.qrEncode?.call('QR test'), const [
      [true],
    ]);
    expect(platform.encodedQr, ['QR test']);

    await _tapText(tester, _l10n.lockPathNew);
    await _tapText(tester, _l10n.lockWordsSaved);
    await _tapText(tester, _l10n.lockNext);
    await _finishSetup(tester);

    expect(core.boot.current, CoreBoot.ready);
    expect(platform.networkPeers, [core.me.current!.pubkey]);
    expect(core.myOffer.current, isNull);

    await _tapHub(tester, _l10n.homeTabContacts);
    await _tapText(tester, _l10n.contactsConnect);
    final other = await platform.addContact(core);
    try {
      await tester.pumpAndSettle();
      expect(find.text(_l10n.connectDoneTitle), findsOneWidget);
      expect(find.text(_l10n.connectNameLabel), findsOneWidget);
      await tester.enterText(find.byType(EditableText), '새 일촌');
      await _tapText(tester, _l10n.connectSaveAndClose);
      expect(core.contacts.current.single.name, '새 일촌');
      expect(find.text(_l10n.connectDoneTitle), findsNothing);
      await platform.clock.advance(const Duration(milliseconds: 500));
      await _tapHub(tester, _l10n.homeTabOffers);
      await _tapText(tester, _l10n.boardPost);
      await tester.enterText(find.byType(EditableText).first, '50000');
      await _tapText(tester, _l10n.boardSubmitNew);
      expect(find.textContaining('₩50,000'), findsWidgets);
      expect(core.myOffer.current?.offer.amount.minor, 50000);
      await platform.deliverUntil(core, other, () => other.contactOffers.current.isNotEmpty);
      expect(other.contactOffers.current.single.offer.amount.minor, 50000);
    } finally {
      unawaited(other.dispose());
    }

    await platform.clock.advance(const Duration(milliseconds: 500));
    await _openSettings(tester);
    expect(find.text(_l10n.settingsAppTitle), findsOneWidget);
    expect(find.text(_l10n.settingsLockNow), findsNothing);
    shell.lock.lock();
    await tester.pump();
    await core.idle;
    expect(core.boot.current, CoreBoot.locked);
    expect(platform.reloads, 1);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
    final confirmInvite = Completer<void>();
    final inviteRequested = Completer<void>();
    platform.invitePublication = () {
      if (!inviteRequested.isCompleted) inviteRequested.complete();
      return confirmInvite.future;
    };
    await tester.pumpWidget(await platform.app());
    await tester.pumpAndSettle();
    expect(find.byType(EditableText), findsNothing);
    await _unlock(tester, '000000');
    expect(find.text(_l10n.lockErrWrongPin), findsOneWidget);
    try {
      await _unlock(tester, _pin);
      expect(inviteRequested.isCompleted, isTrue);
      expect(platform.relay.endpoint(platform.networkPeers.first).status.myOpen, 1);
      await _tapHub(tester, _l10n.homeTabOffers);
      expect(find.textContaining('₩50,000'), findsWidgets);
    } finally {
      confirmInvite.complete();
      await tester.pumpAndSettle();
    }
    expect(platform.vault.countedTries, 2);

    final reopened = tester.widget<IlchonShell>(find.byType(IlchonShell));
    expect(await reopened.core!.resetAll(), const Ok<void, IlchonFailure>(null));
    await tester.pumpAndSettle();
    expect(await platform.vault.status(), isNull);
    expect((reopened.core! as RealCore).boot.current, CoreBoot.setup);
    expect(platform.reloads, 2);
  });

  test('a second registration completes while an empty outbox from the first contact is slow to read', () async {
    final platform = _Platform();
    const thirdWords = 'letter advice cage absurd amount doctor acoustic avoid letter advice cage above';
    Future<RealCore> install(String words, {bool gated = false}) async {
      final peer = PeerId((await platform.derivation.pubkeyOf(words) as Ok<String, IdentityFailure>).value);
      final core = RealCore(
        vault: MemoryProfileVault(platform.clock),
        network: gated ? platform.networkFor(peer, () => null) : platform.relay.endpoint(peer),
        records: platform.relay.records(peer),
        clock: platform.clock,
        entropy: SeededEntropy('registration-${peer.hex}'),
        identityDerivation: platform.derivation,
      );
      addTearDown(core.dispose);
      await core.start(lockHeld: true);
      expect(await core.createIdentityFromWords(words, pin: _pin), const Ok<void, CoreFailure>(null));
      return core;
    }

    final core = await install(_contactWords, gated: true);
    final first = await platform.addContact(core);
    addTearDown(first.dispose);
    await core.postOffer(
      OfferInput(
        side: Side.sell,
        currency: Currency.krw,
        amount: Money.fromMinor(50000)!,
        feePct: 0,
        methods: {PayMethod.lightning},
      ),
    );
    await platform.deliverUntil(core, first, () => first.contactOffers.current.isNotEmpty);
    expect(first.contactOffers.current.single.offer.amount.minor, 50000);
    expect(core.offerSendState.current, isA<OfferSent>());

    final second = await install(thirdWords);
    await core.startConnect();
    await second.startConnect();
    final previousRoom = platform.relay.roomFor(core.me.current!.pubkey, first.me.current!.pubkey);
    final mine = (core.connect.current as ConnectShowing).payload;
    final theirs = (second.connect.current as ConnectShowing).payload;
    final resumeRead = Completer<void>();
    final deliveries = <Future<void>>[];
    platform.beforePendingOutbox = (room) => room == previousRoom ? resumeRead.future : null;
    try {
      await core.submitScan(theirs);
      await second.submitScan(mine);
      for (var pass = 0; pass < 15; pass++) {
        deliveries.add(platform.relay.flush());
        await platform.clock.pump();
      }
      expect(core.connect.current, isA<ConnectDone>());
      expect(second.connect.current, isA<ConnectDone>());
      expect(
        core.contacts.current.map((contact) => contact.peer),
        unorderedEquals([first.me.current!.pubkey, second.me.current!.pubkey]),
      );
    } finally {
      resumeRead.complete();
      await Future.wait(deliveries);
    }
  });

  for (final operation in ['invite publication', 'channel repair', 'failed invite publication']) {
    testWidgets('deploy opens the board with restored contacts while waiting for $operation', (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final platform = _Platform();
      final first = (await platform.derivation.pubkeyOf(_words) as Ok<String, IdentityFailure>).value;
      final second = (await platform.derivation.pubkeyOf(_contactWords) as Ok<String, IdentityFailure>).value;
      final ownerOpensRoom = first.compareTo(second) < 0;
      final ownerWords = ownerOpensRoom ? _words : _contactWords;
      final owner = PeerId(ownerOpensRoom ? first : second);
      final contact = PeerId(ownerOpensRoom ? second : first);
      final other = RealCore(
        vault: MemoryProfileVault(platform.clock),
        network: platform.relay.endpoint(contact),
        records: platform.relay.records(contact),
        clock: platform.clock,
        entropy: SeededEntropy('restored-contact'),
        identityDerivation: platform.derivation,
      );
      addTearDown(() => unawaited(other.dispose()));
      expect(await other.start(lockHeld: true), const Ok<void, IlchonFailure>(null));
      expect(
        await other.createIdentityFromWords(ownerOpensRoom ? _contactWords : _words, pin: _pin),
        const Ok<void, CoreFailure>(null),
      );
      final at = platform.clock.now().epochMs ~/ 1000;
      final list = <String, Object?>{
        'v': 1,
        'c': [
          [contact.hex, '돌아온 일촌', platform.clock.now().epochMs],
        ],
        'd': [],
        'p': '',
      };
      list['p'] = ' ' * (32768 - utf8.encode(jsonEncode(list)).length);
      platform.relay.replaceRecordCopies(owner, [
        RecordCopy(url: 'memory://relay', answered: true, createdAtS: at, body: utf8.encode(jsonEncode(list))),
      ]);

      await tester.pumpWidget(await platform.app());
      await tester.pumpAndSettle();
      final shell = tester.widget<IlchonShell>(find.byType(IlchonShell));
      final core = shell.core! as RealCore;
      await _tapText(tester, _l10n.lockPathRestore);
      await tester.enterText(find.byType(EditableText), ownerWords);
      await _tapText(tester, _l10n.lockNext);
      expect(find.text(_l10n.setupRestoreFoundTitle), findsOneWidget);
      expect(await platform.vault.status(), isNull);
      expect(platform.networkPeers, isEmpty);
      platform.relay.replaceRecordCopies(owner, [const RecordCopy(url: 'wss://relay.coinos.io', answered: true)]);
      final finishRelayWork = Completer<void>();
      final delayRoom = operation == 'channel repair';
      final failInvite = operation == 'failed invite publication';
      if (delayRoom) {
        platform.roomRepair = finishRelayWork.future;
      } else {
        platform.invitePublication = () => finishRelayWork.future;
      }
      await _tapText(tester, _l10n.setupRestoreContinue);
      try {
        await _enterSetupPin(tester);
        await tester.pump(const Duration(seconds: 1));
        expect(find.text(_l10n.boardReceivedTitle), findsOneWidget);
        expect(core.contacts.current.single.name, '돌아온 일촌');
        expect(core.audience.current[contact], isFalse);
        expect(platform.networkPeers, [owner]);
        if (delayRoom) {
          expect(core.contacts.current.single.channel, ChannelView.reopening);
        } else {
          expect(platform.relay.endpoint(owner).myInviteRef, isNull);
        }

        await _tapText(tester, _l10n.boardPost);
        await tester.enterText(find.byType(EditableText).first, '50000');
        await _tapText(tester, _l10n.boardSubmitNew);
        expect(find.text(_l10n.boardReceivedTitle), findsOneWidget);
        expect(core.myOffer.current?.offer.amount.minor, 50000);
        expect(finishRelayWork.isCompleted, isFalse);
        await platform.relay.flush();
        expect(platform.relay.sent.where((message) => message.sender == owner && message.type == 'offer'), isEmpty);
      } finally {
        if (failInvite) {
          finishRelayWork.completeError(StateError('relay failed invite publication'));
        } else {
          finishRelayWork.complete();
        }
        await tester.pumpAndSettle();
      }
      final network = platform.relay.endpoint(owner);
      final room = platform.relay.roomFor(owner, contact);
      expect(await network.rooms(), contains(isA<RoomEntry>().having((entry) => entry.id, 'id', room)));
      expect(core.contacts.current.single.channel, ChannelView.open);
      expect((await platform.relay.records(owner).fetchRecords()).single.body, isNotNull);
      if (failInvite) {
        expect(network.myInviteRef, isNull);
        await platform.clock.advance(const Duration(seconds: 2));
        await tester.pumpAndSettle();
      }
      expect(network.myInviteRef, isNotNull);
      await platform.relay.flush();
      expect(platform.relay.sent.where((message) => message.sender == owner && message.type == 'offer'), isEmpty);
    });
  }
}
