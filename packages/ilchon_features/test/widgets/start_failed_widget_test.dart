import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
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
}
