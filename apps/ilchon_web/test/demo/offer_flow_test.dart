import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ilchon_core/ilchon_core.dart';
import 'package:ilchon_features/board/offer_sheet.dart';
import 'package:ilchon_features/ilchon_features.dart';
import 'package:ilchon_testkit/ilchon_testkit.dart';
import 'package:ilchon_web/demo/demo_core.dart';
import 'package:ilchon_web/demo/demo_rates.dart';

final _l10n = lookupIlchonLocalizations(const Locale('ko'));

final class _History extends RouteInformationProvider with ChangeNotifier implements HistoryPort {
  final List<String?> _entries = [null];
  int _index = 0;
  void Function({required int serial, required String? token})? onPopState;

  @override
  int get serial => _index;

  @override
  void push(String token) {
    _entries.removeRange(_index + 1, _entries.length);
    _entries.add(token);
    _index++;
  }

  @override
  void replace(String? token) => _entries[_index] = token;

  @override
  void back() {
    if (_index == 0) return;
    _index--;
    notifyListeners();
    onPopState?.call(serial: _index, token: _entries[_index]);
  }

  @override
  RouteInformation get value => RouteInformation(
    uri: Uri(path: '/'),
    state: _entries[_index],
  );

  @override
  void routerReportsNewRouteInformation(
    RouteInformation routeInformation, {
    RouteInformationReportingType type = RouteInformationReportingType.none,
  }) {}
}

final class _Activation implements ActivationClock {
  @override
  Instant? lastActivation;
}

void main() {
  // These tests read the Korean copy; the test device is en-US by default.
  setUp(() {
    final dispatcher = TestWidgetsFlutterBinding.ensureInitialized().platformDispatcher;
    dispatcher.localesTestValue = const [Locale('ko')];
    addTearDown(dispatcher.clearLocalesTestValue);
  });
  testWidgets('the board opens my posted offer, and changing the amount shows the new amount on the board', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final clock = VirtualClock(const Instant(1790000000000));
    final lock = await LockSession.open(
      vault: MemoryProfileVault(clock),
      clock: clock,
      page: () => (hidden: false, focused: true, blurCovers: false),
    );
    addTearDown(lock.dispose);
    await lock.create('482915', initial: const []);
    final flow = SetupFlow(
      entropy: SeededEntropy('offer-flow'),
      derivation: FakeIdentityDerivation(),
      lock: lock,
      clock: clock,
    );
    final history = _History();
    final activation = _Activation();
    final controller = NavController(history: history, activation: activation, clock: clock)
      ..boot(serial: 0, token: null, place: const MemoPlace(), hasIdentity: true);
    history.onPopState = controller.onPopState;
    void dispatch(NavEvent event) => switch (event) {
      TapOpen(:final kind) => controller.open(kind),
      Close(:final kind) => controller.close(kind),
      TabSelect(:final tab) => controller.selectTab(tab),
      _ => throw StateError('unexpected ${event.runtimeType}'),
    };
    final core = DemoCore(clock);
    addTearDown(core.dispose);

    await tester.pumpWidget(
      IlchonShell(
        flow: flow,
        lock: lock,
        clock: clock,
        controller: controller,
        screens: appScreens(dispatch),
        history: history,
        reloading: reloadWhenVaultCloses(lock, () {}),
        core: core,
        rates: demoRates,
        online: ValueNotifier<bool>(true),
      ),
    );
    await tester.pumpAndSettle();
    dispatch(const TabSelect(NavTab.board));
    await tester.pumpAndSettle();

    expect(core.myOffer.current!.offer.amount.minor, 1000000);
    expect(find.text(_l10n.boardEdit), findsNothing);
    await tester.ensureVisible(find.text(_l10n.boardWithdraw));
    await tester.pumpAndSettle();
    activation.lastActivation = clock.now();
    await tester.tap(find.text(_l10n.boardWithdraw));
    await tester.pumpAndSettle();
    expect(find.text(_l10n.boardWithdrawTitle), findsOneWidget);

    await tester.tap(find.text(_l10n.boardWithdraw).last);
    await tester.pumpAndSettle();
    expect(core.myOffer.current, isNull);

    await clock.advance(const Duration(milliseconds: 500));
    activation.lastActivation = clock.now();
    await tester.tap(find.text(_l10n.boardPost));
    await tester.pumpAndSettle();
    expect(find.byType(OfferSheet), findsOneWidget);

    await tester.enterText(find.byType(EditableText).first, '100000');
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text(_l10n.boardSubmitNew).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text(_l10n.boardSubmitNew).last);
    await tester.pumpAndSettle();

    expect(find.textContaining('₩100,000'), findsWidgets);
    expect(core.myOffer.current!.offer.amount.minor, 100000);
  });
}
