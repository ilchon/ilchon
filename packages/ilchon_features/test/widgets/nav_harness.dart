import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ilchon_core/ilchon_core.dart';
import 'package:ilchon_design/ilchon_design.dart';
import 'package:ilchon_features/ilchon_features.dart';
import 'package:ilchon_features/l10n/generated/app_localizations.dart';
import 'package:ilchon_testkit/ilchon_testkit.dart';

/// Tests read the Korean copy; the test device is en-US by default.
const _ko = Locale('ko');

/// A browser history in memory. It also feeds its traversals to the Router the way the platform would.
final class FakeHistory extends RouteInformationProvider with ChangeNotifier implements HistoryPort {
  final List<String?> _entries = [null];
  int _index = 0;
  int backCalls = 0;
  int pushCalls = 0;

  @override
  int get serial => _index;

  @override
  void push(String token) {
    pushCalls++;
    _entries.removeRange(_index + 1, _entries.length);
    _entries.add(token);
    _index++;
  }

  @override
  void replace(String? token) => _entries[_index] = token;

  @override
  void back() {
    backCalls++;
    if (_index == 0) return;
    _index--;
    notifyListeners();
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

final class FakeActivation implements ActivationClock {
  @override
  Instant? lastActivation;
}

/// A send that runs outside the screens. Closing a sheet must never reach it.
final class FakeSendJob extends ChangeNotifier {
  int cancelCalls = 0;
  bool done = false;

  void cancel() => cancelCalls++;

  void finish() {
    done = true;
    notifyListeners();
  }
}

final class NavHarness {
  NavHarness({bool identity = true, this.job}) {
    clock = VirtualClock(const Instant(1000000));
    controller = NavController(history: history, activation: activation, clock: clock);
    controller.boot(serial: 0, token: null, place: const MemoPlace(), hasIdentity: identity);
    delegate = IlchonRouterDelegate(
      controller: controller,
      history: history,
      screens: ScreenTable(
        root: (context, tab) => Center(child: Text('root-${tab.name}')),
        layers: {
          for (final kind in LayerKind.values) kind: (context) => Center(child: Text('layer-${kind.name}')),
          if (job != null)
            LayerKind.receiveSheet: (context) =>
                ListenableBuilder(listenable: job!, builder: (context, _) => Text(job!.done ? 'send-done' : 'sending')),
          if (job != null)
            LayerKind.room: (context) => ListenableBuilder(
              listenable: job!,
              builder: (context, _) => Text(job!.done ? 'card-done' : 'card-pending'),
            ),
        },
      ),
    );
  }

  final FakeSendJob? job;
  final history = FakeHistory();
  final activation = FakeActivation();
  late final VirtualClock clock;
  late final NavController controller;
  late final IlchonRouterDelegate delegate;

  Widget get app => IlchonApp.router(
    locale: _ko,
    routerDelegate: delegate,
    routeInformationParser: const IlchonRouteParser(),
    routeInformationProvider: history,
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
  );

  /// A user tap that opens [kind]: a fresh user activation, then the open request.
  Future<void> tapOpen(WidgetTester tester, LayerKind kind) async {
    clock.setWallClock(Instant(clock.now().epochMs + 1000));
    activation.lastActivation = clock.now();
    controller.open(kind);
    await tester.pumpAndSettle();
  }

  /// Opens the chain of layers that leads to [kind], starting from the first parent in the route table.
  Future<void> reach(WidgetTester tester, LayerKind kind) async {
    final parents = specOfKind(kind).parents;
    if (parents.isEmpty) return;
    switch (parents.first) {
      case LayerParent(:final kind):
        await reach(tester, kind);
      case TabParent(:final tab):
        controller.selectTab(tab);
        await tester.pumpAndSettle();
      case RootParent():
        break;
    }
    await tapOpen(tester, kind);
  }
}
