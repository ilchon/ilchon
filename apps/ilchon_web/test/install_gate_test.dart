@Tags(['web'])
@TestOn('browser')
library;

import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ilchon_features/l10n/generated/ilchon_localizations.dart';
import 'package:ilchon_web/build_kind.dart';
import 'package:ilchon_web/composition_root.dart';
import 'package:web/web.dart' as web;

@JS('Object.defineProperty')
external void _defineProperty(JSObject target, JSString key, JSObject descriptor);

void _setNavigatorProperty(String property, JSAny? value) {
  final navigator = web.window.navigator;
  final key = property.toJS;
  final descriptor = JSObject()
    ..setProperty('configurable'.toJS, true.toJS)
    ..setProperty('value'.toJS, value);
  _defineProperty(navigator, key, descriptor);
  addTearDown(() => navigator.delete(key));
}

void _openPage(WidgetTester tester, {required String userAgent, bool installed = false, Map<String, String>? query}) {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  tester.binding.platformDispatcher.localesTestValue = const [Locale('ko')];
  addTearDown(tester.view.reset);
  addTearDown(tester.binding.platformDispatcher.clearLocalesTestValue);
  final errorWidgetBuilder = ErrorWidget.builder;
  addTearDown(() => ErrorWidget.builder = errorWidgetBuilder);

  _setNavigatorProperty('userAgent', userAgent.toJS);
  _setNavigatorProperty('standalone', installed.toJS);
  final history = web.window.history;
  final initialPage = Uri.base;
  final initialState = history.state;
  history.replaceState(initialState, '', initialPage.replace(queryParameters: query ?? const {}).toString());
  addTearDown(() => history.replaceState(initialState, '', initialPage.toString()));
}

final _copy = lookupIlchonLocalizations(const Locale('ko'));

void _startDeploy() {
  // A missing Web Locks manager completes port opening in the widget test's fake async zone.
  // Supplying a network factory also keeps the service worker out of these gate tests.
  _setNavigatorProperty('locks', null);
  unawaited(runIlchon(BuildKind.deploy, networkForIdentity: (_) => throw StateError('profile lock unavailable')));
}

Finder _findNoticeText(String text) => find.byWidgetPredicate((w) => w is Text && (w.semanticsLabel ?? w.data) == text);

void main() {
  testWidgets('deploy requires Android home-screen installation without a browser continue button', (tester) async {
    _openPage(tester, userAgent: 'Android');
    _startDeploy();
    await tester.pumpAndSettle();

    expect(find.text(_copy.shellInstallAndroidTitle), findsOneWidget);
    expect(find.text(_copy.installAndroidManual), findsOneWidget);
    expect(find.text(_copy.installIosContinue), findsNothing);
    expect(_findNoticeText(_copy.lockErrGeneric), findsNothing);
  });

  testWidgets('deploy requires iOS home-screen installation and ignores preview and test queries', (tester) async {
    _openPage(tester, userAgent: 'iPhone', query: {'gate': 'phoneOnly', 'ilchon_test': 'standalone,nolock'});
    _startDeploy();
    await tester.pumpAndSettle();

    expect(find.text(_copy.installIosStep2), findsOneWidget);
    expect(find.text(_copy.installGateTitle), findsNothing);
    expect(find.text(_copy.installIosContinue), findsNothing);
    expect(_findNoticeText(_copy.lockErrGeneric), findsNothing);
  });

  testWidgets('deploy skips installation guidance for an installed Android app', (tester) async {
    _openPage(tester, userAgent: 'Android', installed: true);
    _startDeploy();
    await tester.pumpAndSettle();

    expect(find.text(_copy.shellInstallAndroidTitle), findsNothing);
    expect(_findNoticeText(_copy.lockErrGeneric), findsOneWidget);
  });

  testWidgets('deploy skips installation guidance for an installed app even with forcing queries', (tester) async {
    _openPage(tester, userAgent: 'iPhone', installed: true, query: {'gate': 'installIos', 'ilchon_test': 'browser'});
    _startDeploy();
    await tester.pumpAndSettle();

    expect(find.text(_copy.installIosTitle), findsNothing);
    expect(_findNoticeText(_copy.lockErrGeneric), findsOneWidget);
  });

  testWidgets('dev still honors the install preview query', (tester) async {
    _openPage(tester, userAgent: 'Android', query: {'gate': 'installIos'});
    await runIlchon(BuildKind.dev);
    await tester.pumpAndSettle();

    expect(find.text(_copy.installIosStep2), findsOneWidget);
    expect(find.text(_copy.installAndroidManual), findsNothing);
  });

  testWidgets('test keeps a browser continue button on non-installed mobile browsers', (tester) async {
    _openPage(tester, userAgent: 'iPhone');
    _setNavigatorProperty('locks', null);
    unawaited(runIlchon(BuildKind.test));
    await tester.pumpAndSettle();

    expect(find.text(_copy.installIosStep2), findsOneWidget);
    expect(find.text(_copy.installIosContinue), findsOneWidget);
    expect(_findNoticeText(_copy.lockErrGeneric), findsNothing);

    await tester.tap(find.text(_copy.installIosContinue));
    await tester.pumpAndSettle();
    expect(_findNoticeText(_copy.lockErrGeneric), findsOneWidget);
  });
}
