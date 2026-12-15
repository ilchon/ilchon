import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ilchon_core/ilchon_core.dart';
import 'package:ilchon_design/ilchon_design.dart';
import 'package:ilchon_features/app/root_tabs.dart';
import 'package:ilchon_features/chats/chats_tab.dart';
import 'package:ilchon_features/connect/connect_screen.dart';
import 'package:ilchon_features/contacts/contact_sheet.dart';
import 'package:ilchon_features/contacts/contacts_tab.dart';
import 'package:ilchon_features/contacts/delete_contact_dialog.dart';
import 'package:ilchon_features/ilchon_features.dart';
import 'package:ilchon_testkit/ilchon_testkit.dart';
import 'package:provider/provider.dart';

final _l10n = lookupIlchonLocalizations(const Locale('ko'));
const _now = Instant(1767225600000);
const _ana = PeerId('aa');
const _bo = PeerId('bb');

final class _Stream<T> implements ViewStream<T> {
  _Stream(this.current);

  @override
  T current;
  bool get hasListener => _ctl.hasListener;
  final _ctl = StreamController<T>.broadcast();

  void push(T value) {
    current = value;
    _ctl.add(value);
  }

  @override
  Stream<T> get changes => _ctl.stream;
}

final class _FakeCore implements IlchonCore, ContactRenaming, ContactDeleting {
  final rooms = <PeerId, _Stream<TradeView?>>{};
  final deleted = <PeerId>[];
  bool deleteResult = true;
  bool shareResult = true;

  @override
  final openRelays = _Stream(1);

  @override
  _Stream<TradeView?> tradeView(PeerId peer) => rooms.putIfAbsent(peer, () => _Stream<TradeView?>(null));

  @override
  Future<bool> remove(PeerId peer) async {
    deleted.add(peer);
    if (deleteResult) contactsStream.push(contactsStream.current.where((contact) => contact.peer != peer).toList());
    return deleteResult;
  }

  @override
  Future<Result<void, IlchonFailure>> include(PeerId peer) => _setSharing(peer, true);

  @override
  Future<Result<void, IlchonFailure>> exclude(PeerId peer) => _setSharing(peer, false);

  Future<Result<void, IlchonFailure>> _setSharing(PeerId peer, bool value) async {
    if (!shareResult) return const Err(IlchonFailure.notSaved);
    audienceStream.push({...audienceStream.current, peer: value});
    return const Ok(null);
  }

  final _relockDelay = _Stream(RelockDelay.fiveMinutes);

  @override
  ViewStream<RelockDelay> watchRelockDelay() => _relockDelay;

  @override
  Future<Result<void, IlchonFailure>> setRelockDelay(RelockDelay delay) async {
    _relockDelay.push(delay);
    return const Ok(null);
  }

  bool renameResult = true;
  final renames = <String>[];

  @override
  Future<bool> rename(PeerId peer, String name) async {
    renames.add('${peer.hex}:$name');
    return renameResult;
  }

  final connectStream = _Stream<ConnectView>(const ConnectIdle());
  final contactsStream = _Stream<List<ContactView>>(const []);
  final audienceStream = _Stream<Map<PeerId, bool>>(const {});
  _Stream<Map<PeerId, bool>>? customDefaultAudience;
  final myOfferStream = _Stream<MyOfferView?>(null);
  final calls = <String>[];

  @override
  ViewStream<ConnectView> get connect => connectStream;

  @override
  ViewStream<List<ContactView>> get contacts => contactsStream;

  @override
  ViewStream<Map<PeerId, bool>> get audience => audienceStream;

  @override
  ViewStream<Map<PeerId, bool>> get defaultAudience => customDefaultAudience ?? audienceStream;

  @override
  ViewStream<MyOfferView?> get myOffer => myOfferStream;

  @override
  Future<Result<void, IlchonFailure>> startConnect() async {
    calls.add('start');
    return const Ok(null);
  }

  @override
  Future<Result<void, IlchonFailure>> cancelConnect() async {
    calls.add('cancel');
    return const Ok(null);
  }

  @override
  Future<Result<void, IlchonFailure>> submitScan(String text, {ScanVia via = ScanVia.camera}) async {
    calls.add('scan:$text:${via.name}');
    return const Ok(null);
  }

  @override
  Future<Result<void, CoreFailure>> openTrade(PeerId peer, {String? offerId}) async => const Ok(null);

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError('${invocation.memberName}');
}

final class _Delegate extends RouterDelegate<Object> with ChangeNotifier {
  _Delegate(this.child);

  final Widget child;

  @override
  Widget build(BuildContext context) => Navigator(
    pages: [ScreenPage<void>(key: const ValueKey('page'), child: child, closeLabel: 'close')],
    onDidRemovePage: (_) {},
  );

  @override
  Future<void> setNewRoutePath(Object configuration) async {}

  @override
  Future<bool> popRoute() async => false;
}

Future<void> _host(
  WidgetTester tester, {
  required _FakeCore core,
  required Widget Function(NavDispatch) screen,
  required List<NavEvent> events,
  PeerFocus? focus,
  QrEncode? qr,
  IlchonThemeMode themeMode = IlchonThemeMode.light,
}) async {
  tester.view.physicalSize = const Size(390, 1200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        Provider<IlchonCore>.value(value: core),
        Provider<Clock>.value(value: VirtualClock(_now)),
        ChangeNotifierProvider<PeerFocus>.value(value: focus ?? PeerFocus()),
        if (qr != null) Provider<QrEncode>.value(value: qr),
      ],
      child: IlchonApp.router(
        locale: const Locale('ko'),
        routerDelegate: _Delegate(screen(events.add)),
        themeMode: themeMode,
        routeInformationParser: const IlchonRouteParser(),
        localizationsDelegates: IlchonLocalizations.localizationsDelegates,
        supportedLocales: IlchonLocalizations.supportedLocales,
      ),
    ),
  );
  await tester.pump(const Duration(milliseconds: 400));
}

Future<void> _unmount(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(seconds: 1));
}

ContactView _contact(PeerId peer, String name, {ChannelView channel = ChannelView.open, bool restored = false}) =>
    ContactView(peer: peer, name: name, since: _now, channel: channel, restored: restored);

void main() {
  testWidgets('contacts renders in dark mode', (tester) async {
    await _host(
      tester,
      core: _FakeCore(),
      events: [],
      themeMode: IlchonThemeMode.dark,
      screen: (dispatch) => ContactsTab(dispatch: dispatch),
    );

    expect(find.text(_l10n.contactsIntro), findsNothing);
    expect(find.text('일촌 추가'), findsOneWidget);
    expect(find.text(keepKoreanWords(_l10n.contactsEmptyBody)), findsOneWidget);
    expect(find.text(_l10n.contactsEmptyTitle), findsOneWidget);
    expect(tester.takeException(), isNull);
    await _unmount(tester);
  });

  testWidgets('chats tab sorts rooms by latest activity with unread badge and contacts tab stays contacts-only', (
    tester,
  ) async {
    final core = _FakeCore();
    final ana = _contact(_ana, 'Ana');
    final bo = _contact(_bo, 'Bo');
    core.contactsStream.current = [ana, bo];
    final done = DoneLine(
      id: 'd',
      mine: true,
      at: const Instant(1),
      amount: Money.fromMinor(50000)!,
      currency: Currency.krw,
      isForCurrentTrade: true,
    );
    core.tradeView(_ana).current = TradeView(peer: ana, entries: [done]);
    core.tradeView(_bo).current = TradeView(
      peer: bo,
      entries: const [
        ChatLine(id: 'in', at: Instant(2), mine: false, text: 'Hi'),
        ChatLine(id: 'out', at: Instant(3), mine: true, text: 'Hello'),
      ],
    );
    final focus = PeerFocus();
    final events = <NavEvent>[];
    await _host(
      tester,
      core: core,
      focus: focus,
      events: events,
      screen: (d) => RootTabs(
        tab: NavTab.chats,
        dispatch: d,
        child: ChatsTab(dispatch: d),
      ),
    );
    expect(find.text(_l10n.contactsActiveTradesTitle), findsNothing);
    expect(find.text('Ana'), findsOneWidget);
    expect(find.text('Bo'), findsOneWidget);
    expect(find.textContaining('Hello'), findsOneWidget);
    expect(find.textContaining(_l10n.chatsDonePreview('₩50,000')), findsOneWidget);
    expect(tester.getTopLeft(find.text('Bo')).dy, lessThan(tester.getTopLeft(find.text('Ana')).dy));
    expect(find.text(_l10n.contactsUnreadBadge), findsOneWidget);
    expect(find.text('1'), findsOneWidget);
    await tester.tap(find.text('Bo'));
    expect(focus.peer, _bo);
    expect(events.single, isA<TapOpen>().having((e) => e.kind, 'kind', LayerKind.room));

    focus.markSeen(_bo, 'in');
    await tester.pumpAndSettle();
    expect(find.text(_l10n.contactsUnreadBadge), findsNothing);
    expect(find.text('1'), findsNothing);
    core
        .tradeView(_ana)
        .push(
          TradeView(
            peer: ana,
            entries: [
              done,
              const ChatLine(id: 'new', at: Instant(4), mine: false, text: 'Hi'),
            ],
          ),
        );
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.text('Ana')).dy, lessThan(tester.getTopLeft(find.text('Bo')).dy));
    expect(find.text(_l10n.contactsUnreadBadge), findsOneWidget);

    core.contactsStream.push([bo]);
    await tester.pumpAndSettle();
    expect(core.tradeView(_ana).hasListener, isFalse);
    expect(find.text('Ana'), findsNothing);
    expect(find.text(_l10n.contactsUnreadBadge), findsNothing);
    core.tradeView(_bo).push(TradeView(peer: bo, entries: const []));
    await tester.pumpAndSettle();
    expect(find.text(_l10n.chatsEmptyTitle), findsOneWidget);

    await _host(
      tester,
      core: core,
      focus: focus,
      events: events,
      screen: (d) => ContactsTab(dispatch: d),
    );
    expect(find.text(_l10n.contactsActiveTradesTitle), findsNothing);
    expect(find.text('Bo'), findsOneWidget);
    await _unmount(tester);
    expect(core.tradeView(_bo).hasListener, isFalse);
  });

  testWidgets('sharing follows the core and a failed change keeps the previous value', (tester) async {
    final core = _FakeCore();
    core.contactsStream.current = [_contact(_ana, 'Ana', restored: true)];
    await _host(
      tester,
      core: core,
      focus: PeerFocus()..choose(_ana),
      events: [],
      screen: (d) => ContactSheet(dispatch: d),
    );
    final toggle = find.byType(IlchonToggle);
    expect(find.text(keepKoreanWords(_l10n.contactsNameHelper)), findsOneWidget);
    expect(tester.widget<IlchonToggle>(toggle).value, isFalse);
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(core.audience.current[_ana], isTrue);
    expect(tester.widget<IlchonToggle>(toggle).value, isTrue);

    core.shareResult = false;
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(find.text(_l10n.contactsAudienceFailed), findsOneWidget);
    expect(tester.widget<IlchonToggle>(toggle).value, isTrue);
    core.shareResult = true;
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(core.audience.current[_ana], isFalse);
    expect(tester.widget<IlchonToggle>(toggle).value, isFalse);
    await _unmount(tester);
  });

  testWidgets('contact sheet distinguishes current-excluded vs default-on sharing state', (tester) async {
    final core = _FakeCore()
      ..contactsStream.current = [_contact(_ana, 'Ana')]
      ..myOfferStream.current = MyOfferView(
        offer: OfferNotice(
          id: 'a' * 32,
          n: 1,
          side: Side.buy,
          currency: Currency.krw,
          amount: Money.fromMinor(50000)!,
          feePct: 0,
          methods: const {PayMethod.lightning},
          createdAt: _now,
        ),
        postedAt: _now,
      )
      ..audienceStream.current = {_ana: false}
      ..customDefaultAudience = _Stream<Map<PeerId, bool>>({_ana: true});
    await _host(
      tester,
      core: core,
      focus: PeerFocus()..choose(_ana),
      events: [],
      screen: (d) => ContactSheet(dispatch: d),
    );
    expect(find.text(_l10n.contactsReceivesCurrentExcluded), findsOneWidget);
    await _unmount(tester);
  });

  for (final success in [true, false]) {
    testWidgets('deleting opens DeleteContactDialog and dialog closes only on success ($success)', (tester) async {
      final core = _FakeCore()..deleteResult = success;
      core.contactsStream.current = [_contact(_ana, 'Ana')];
      final focus = PeerFocus()..choose(_ana);
      final sheetEvents = <NavEvent>[];
      await _host(
        tester,
        core: core,
        focus: focus,
        events: sheetEvents,
        screen: (d) => ContactSheet(dispatch: d),
      );
      await tester.tap(find.text(_l10n.contactsDeleteAction));
      await tester.pumpAndSettle();
      expect(sheetEvents, [const TapOpen(LayerKind.deleteContactDialog)]);

      final dialogEvents = <NavEvent>[];
      await _host(
        tester,
        core: core,
        focus: focus,
        events: dialogEvents,
        screen: (d) => DeleteContactDialog(dispatch: d),
      );
      expect(find.text(_l10n.contactsDeleteBody), findsOneWidget);
      expect(tester.widget<IlchonConfirmDialog>(find.byType(IlchonConfirmDialog)).destructive, isTrue);
      await tester.tap(find.text(_l10n.uiCancel));
      await tester.pumpAndSettle();
      expect(core.deleted, isEmpty);
      expect(dialogEvents, [const Close(LayerKind.deleteContactDialog)]);

      dialogEvents.clear();
      await tester.tap(find.text(_l10n.contactsDeleteConfirm));
      await tester.pumpAndSettle();
      expect(core.deleted, [_ana]);
      if (success) {
        expect(find.text(_l10n.contactsDeleteSuccess), findsOneWidget);
        expect(dialogEvents, [const Close(LayerKind.deleteContactDialog)]);
      } else {
        expect(find.text(keepKoreanWords(_l10n.contactsDeleteFailed)), findsOneWidget);
        expect(find.byType(DeleteContactDialog), findsOneWidget);
        expect(dialogEvents, isEmpty);
      }
      await _unmount(tester);
    });
  }

  group('contacts search and naming', () {
    testWidgets('the name field filters the list and says when nobody matches', (tester) async {
      final core = _FakeCore();
      core.contactsStream.current = [_contact(_ana, 'Ana'), _contact(_bo, 'Bo')];
      await _host(
        tester,
        core: core,
        events: [],
        screen: (d) => ContactsTab(dispatch: d),
      );
      expect(find.text(_l10n.contactsSearchLabel), findsOneWidget);

      await tester.enterText(find.byType(EditableText), 'an');
      await tester.pump();
      expect(find.text('Ana'), findsOneWidget);
      expect(find.text('Bo'), findsNothing);

      await tester.enterText(find.byType(EditableText), 'zzz');
      await tester.pump();
      expect(find.text(_l10n.contactsSearchEmpty), findsOneWidget);
      await _unmount(tester);
    });

    testWidgets('a failed rename shows the save failure, a later success does not', (tester) async {
      final core = _FakeCore()..renameResult = false;
      core.contactsStream.current = [_contact(_ana, 'Ana')];
      final focus = PeerFocus()..choose(_ana);
      await _host(
        tester,
        core: core,
        events: [],
        focus: focus,
        screen: (d) => ContactSheet(dispatch: d),
      );

      await tester.enterText(find.byType(EditableText).first, 'Anna');
      await tester.tap(find.text(_l10n.contactsSave));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(core.renames, ['aa:Anna']);
      expect(find.text(_l10n.contactsSaveFailed), findsOneWidget);

      core.renameResult = true;
      await tester.tap(find.text(_l10n.contactsSave));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text(_l10n.contactsSaveFailed), findsNothing);
      await _unmount(tester);
    });
  });

  group('connect naming', () {
    testWidgets('done asks for a name and shows the save failure', (tester) async {
      final core = _FakeCore()..renameResult = false;
      final events = <NavEvent>[];
      await _host(
        tester,
        core: core,
        events: events,
        screen: (d) => ConnectScreen(dispatch: d),
      );
      core.connectStream.push(ConnectDone(_contact(_bo, 'Bo')));
      await tester.pump();
      expect(find.text(_l10n.connectNameLabel), findsOneWidget);

      await tester.enterText(find.byType(EditableText).first, 'fail');
      await tester.tap(find.text(_l10n.connectSaveAndClose));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text(_l10n.connectSaveFailed), findsOneWidget);
      expect(events.whereType<Close>(), isEmpty);
      await _unmount(tester);
    });
  });
}
