import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ilchon_design/ilchon_design.dart';
import 'package:ilchon_features/ilchon_features.dart';
import 'package:ilchon_features/l10n/generated/app_localizations.dart';

final _l10n = lookupAppLocalizations(const Locale('ko'));

void main() {
  testWidgets('each failure shows its own notice', (tester) async {
    await tester.pumpWidget(const StartFailedApp(failure: StartFailure.storage));
    await tester.pumpAndSettle();
    expect(find.text(_l10n.lockErrStorageUnavailable), findsOneWidget);

    await tester.pumpWidget(const StartFailedApp(failure: StartFailure.engine));
    await tester.pumpAndSettle();
    expect(find.text(_l10n.lockErrGeneric), findsOneWidget);
  });

  testWidgets('a failure screen follows the chosen appearance', (tester) async {
    final theme = IlchonThemeController(IlchonAppearance.dark);
    addTearDown(theme.dispose);
    await tester.pumpWidget(StartFailedApp(failure: StartFailure.storage, themeController: theme));
    await tester.pumpAndSettle();
    final notice = find.text(_l10n.lockErrStorageUnavailable);
    expect(IlchonTheme.of(tester.element(notice)).colors.brightness, Brightness.dark);

    theme.setAppearance(IlchonAppearance.light);
    await tester.pumpAndSettle();
    expect(IlchonTheme.of(tester.element(notice)).colors.brightness, Brightness.light);
  });

  testWidgets('without a chosen appearance the failure screen is light', (tester) async {
    await tester.pumpWidget(const StartFailedApp(failure: StartFailure.engine));
    await tester.pumpAndSettle();
    final notice = find.text(_l10n.lockErrGeneric);
    expect(IlchonTheme.of(tester.element(notice)).colors.brightness, Brightness.light);
  });
}
