import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ilchon_core/ilchon_core.dart';
import 'package:ilchon_design/ilchon_design.dart';
import 'package:ilchon_features/connect/connect_screen.dart';
import 'package:ilchon_features/contacts/contact_sheet.dart';
import 'package:ilchon_features/contacts/contacts_tab.dart';
import 'package:ilchon_features/ilchon_features.dart';
import 'package:ilchon_features/l10n/generated/app_localizations.dart';
import 'package:ilchon_testkit/ilchon_testkit.dart';
import 'package:provider/provider.dart';

final _l10n = lookupAppLocalizations(const Locale('ko'));
const _now = Instant(1767225600000);
const _ana = PeerId('aa');
const _bo = PeerId('bb');

final class _Stream<T> implements ViewStream<T> {
  _Stream(this.current);

  @override
  T current;
  final _ctl = StreamController<T>.broadcast();

  void push(T value) {
    current = value;
    _ctl.add(value);
  }

  @override
  Stream<T> get changes => _ctl.stream;
}

final class _FakeCore implements IlchonCore, ContactRenaming {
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
  final calls = <String>[];

  @override
  ViewStream<ConnectView> get connect => connectStream;

  @override
  ViewStream<List<ContactView>> get contacts => contactsStream;

  @override
  ViewStream<Map<PeerId, bool>> get audience => audienceStream;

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
        routerDelegate: _Delegate(screen(events.add)),
        themeMode: themeMode,
        routeInformationParser: const IlchonRouteParser(),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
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

    expect(find.text(_l10n.contactsIntro), findsOneWidget);
    expect(find.text(_l10n.contactsEmptyTitle), findsOneWidget);
    expect(tester.takeException(), isNull);
    await _unmount(tester);
  });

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
