import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ilchon_core/ilchon_core.dart';
import 'package:ilchon_design/ilchon_design.dart';
import 'package:ilchon_features/connect/qr_view.dart';
import 'package:ilchon_features/ilchon_features.dart';
import 'package:ilchon_features/l10n/generated/app_localizations.dart';
import 'package:ilchon_testkit/ilchon_testkit.dart';

/// Tests read the Korean copy; the test device is en-US by default.
const _ko = Locale('ko');

final _l10n = lookupAppLocalizations(const Locale('ko'));

Future<void> _phone(WidgetTester tester) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

void main() {
  group('install guidance', () {
    testWidgets('iOS shows the three steps, the warning and a skip', (tester) async {
      await _phone(tester);
      var skipped = 0;
      await tester.pumpWidget(
        InstallGuidanceApp(
          locale: _ko,
          kind: InstallScreenKind.iosAddToHome,
          link: 'https://x.test/',
          onContinue: () => skipped++,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text(_l10n.installIosTitle), findsOneWidget);
      expect(find.text(_l10n.installIosStep2), findsOneWidget);
      expect(find.text(_l10n.installIosWarn), findsOneWidget);
      await tester.tap(find.text(_l10n.installIosContinue));
      expect(skipped, 1);
    });

    testWidgets('the guidance follows the chosen dark appearance', (tester) async {
      await _phone(tester);
      final theme = IlchonThemeController(IlchonAppearance.dark);
      addTearDown(theme.dispose);
      await tester.pumpWidget(
        InstallGuidanceApp(
          locale: _ko,
          kind: InstallScreenKind.iosAddToHome,
          link: 'https://x.test/',
          onContinue: () {},
          themeController: theme,
        ),
      );
      await tester.pumpAndSettle();

      final title = find.text(_l10n.installIosTitle);
      expect(title, findsOneWidget);
      expect(IlchonTheme.of(tester.element(title)).colors.brightness, Brightness.dark);
    });

    testWidgets('Android offers the install button and the manual way', (tester) async {
      await _phone(tester);
      var installs = 0;
      await tester.pumpWidget(
        InstallGuidanceApp(
          locale: _ko,
          kind: InstallScreenKind.androidInstall,
          link: 'https://x.test/',
          onInstall: () => installs++,
          onContinue: () {},
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text(_l10n.shellInstallAndroidTitle), findsOneWidget);
      expect(find.text(_l10n.installAndroidManual), findsOneWidget);
      await tester.tap(find.text(_l10n.installAndroidButton));
      expect(installs, 1);
    });

    for (final (kind, title) in [
      (InstallScreenKind.phoneOnly, _l10n.installGateTitle),
      (InstallScreenKind.inAppBrowser, _l10n.installInappTitle),
    ]) {
      testWidgets('the ${kind.name} screen copies the link and says so', (tester) async {
        await _phone(tester);
        final copied = <String>[];
        await tester.pumpWidget(
          InstallGuidanceApp(
            locale: _ko,
            kind: kind,
            link: 'https://x.test/',
            copy: (text) async {
              copied.add(text);
              return true;
            },
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text(title), findsOneWidget);
        expect(find.text(_l10n.installIosContinue), findsNothing);

        await tester.tap(find.text(_l10n.installCopyLink));
        await tester.pumpAndSettle();
        expect(find.text(_l10n.installLinkCopied), findsOneWidget);
        expect(copied, ['https://x.test/']);
      });
    }

    testWidgets('the phoneOnly screen shows the link as a QR to scan with the phone', (tester) async {
      await _phone(tester);
      final encoded = <String>[];
      await tester.pumpWidget(
        InstallGuidanceApp(
          locale: _ko,
          kind: InstallScreenKind.phoneOnly,
          link: 'https://x.test/',
          qrEncode: (text) {
            encoded.add(text);
            return [
              [true, false],
              [false, true],
            ];
          },
        ),
      );
      await tester.pumpAndSettle();

      expect(encoded, ['https://x.test/']);
      expect(find.byType(QrView), findsOneWidget);
      expect(find.text('https://x.test/'), findsOneWidget);
    });

    testWidgets('the phoneOnly screen keeps the link when the QR cannot be drawn', (tester) async {
      await _phone(tester);
      await tester.pumpWidget(
        InstallGuidanceApp(
          locale: _ko,
          kind: InstallScreenKind.phoneOnly,
          link: 'https://x.test/',
          qrEncode: (_) => const [],
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(QrView), findsNothing);
      expect(find.text('https://x.test/'), findsOneWidget);
      expect(find.text(_l10n.installCopyLink), findsOneWidget);
    });
  });

  group('start failed', () {
    testWidgets('a damaged store asks before it resets', (tester) async {
      await _phone(tester);
      var resets = 0;
      await tester.pumpWidget(
        StartFailedApp(locale: _ko, failure: StartFailure.storageDamaged, onReset: () async => resets++),
      );
      await tester.pumpAndSettle();

      expect(find.text(_l10n.shellStorageDamagedTitle), findsOneWidget);
      await tester.tap(find.text(_l10n.shellStorageReset));
      await tester.pumpAndSettle();
      expect(resets, 0);

      await tester.tap(
        find.descendant(of: find.byType(IlchonConfirmDialog), matching: find.text(_l10n.lockResetConfirm)),
      );
      await tester.pumpAndSettle();
      expect(resets, 1);
    });

    testWidgets('a failed wipe keeps the damaged storage screen open and can be retried', (tester) async {
      await _phone(tester);
      final vault = MemoryProfileVault(VirtualClock(const Instant(1790000000000)));
      await vault.create('482915', initial: const []);
      vault.failNext(VaultFailure.resetFailed);
      var reloads = 0;
      await tester.pumpWidget(
        StartFailedApp(
          locale: _ko,
          failure: StartFailure.storageDamaged,
          onReset: () async {
            await vault.wipe();
            reloads++;
          },
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text(_l10n.shellStorageReset));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(of: find.byType(IlchonConfirmDialog), matching: find.text(_l10n.lockResetConfirm)),
      );
      await tester.pumpAndSettle();

      expect(find.text(_l10n.shellStorageDamagedTitle), findsOneWidget);
      expect(find.text(_l10n.shellStorageResetFailed), findsOneWidget);
      expect(await vault.status(), isNotNull);
      expect(reloads, 0);

      await tester.tap(find.text(_l10n.shellResetRetry));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(of: find.byType(IlchonConfirmDialog), matching: find.text(_l10n.lockResetConfirm)),
      );
      await tester.pumpAndSettle();

      expect(find.text(_l10n.shellStorageResetFailed), findsNothing);
      expect(await vault.status(), isNull);
      expect(reloads, 1);
    });

    testWidgets('copy log puts the log on the clipboard and says so', (tester) async {
      await _phone(tester);
      String? copied;
      await tester.pumpWidget(
        StartFailedApp(
          locale: _ko,
          failure: StartFailure.storeNewer,
          log: 'start-failure: storeNewer',
          copy: (text) async {
            copied = text;
            return true;
          },
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text(_l10n.shellStoreNewerTitle), findsOneWidget);
      await tester.tap(find.text(_l10n.uiCopyLogCopy));
      await tester.pumpAndSettle();
      expect(copied, 'start-failure: storeNewer');
      expect(find.text(_l10n.uiCopyLogCopied), findsOneWidget);
    });

    testWidgets('reload shows only when the start gives one', (tester) async {
      await _phone(tester);
      await tester.pumpWidget(const StartFailedApp(locale: _ko, failure: StartFailure.engine));
      await tester.pumpAndSettle();
      expect(find.text(_l10n.shellReload), findsNothing);

      var reloads = 0;
      await tester.pumpWidget(StartFailedApp(locale: _ko, failure: StartFailure.engine, onReload: () => reloads++));
      await tester.pumpAndSettle();
      await tester.tap(find.text(_l10n.shellReload));
      expect(reloads, 1);
    });
  });

  group('crash screen', () {
    testWidgets('offers reload without exposing a log', (tester) async {
      await _phone(tester);
      var reloads = 0;
      await tester.pumpWidget(
        SingleScreenApp(
          locale: _ko,
          pageKey: 'crash',
          child: CrashScreen(onReload: () => reloads++),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text(_l10n.shellCrashTitle), findsOneWidget);
      expect(find.text(_l10n.shellCrashBody), findsOneWidget);
      expect(find.text(_l10n.uiCopyLogCopy), findsNothing);
      await tester.tap(find.text(_l10n.shellCrashReload));
      expect(reloads, 1);
    });

    testWidgets('keeps the chosen dark appearance', (tester) async {
      await _phone(tester);
      final theme = IlchonThemeController(IlchonAppearance.dark);
      addTearDown(theme.dispose);
      await tester.pumpWidget(
        SingleScreenApp(
          locale: _ko,
          pageKey: 'crash',
          themeController: theme,
          child: CrashScreen(onReload: () {}),
        ),
      );
      await tester.pumpAndSettle();

      final title = find.text(_l10n.shellCrashTitle);
      expect(IlchonTheme.of(tester.element(title)).colors.brightness, Brightness.dark);
    });
  });

  group('offline banner', () {
    testWidgets('shows while offline and goes away when the browser is back', (tester) async {
      await _phone(tester);
      final online = ValueNotifier<bool>(false);
      addTearDown(online.dispose);
      await tester.pumpWidget(
        SingleScreenApp(
          locale: _ko,
          pageKey: 'offline-test',
          child: OfflineLayout(online: online, child: const SizedBox.expand()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(_l10n.shellOfflineBanner), findsOneWidget);

      online.value = true;
      await tester.pumpAndSettle();
      expect(find.text(_l10n.shellOfflineBanner), findsNothing);

      online.value = false;
      await tester.pumpAndSettle();
      expect(find.text(_l10n.shellOfflineBanner), findsOneWidget);
    });

    testWidgets('the strip sits above the screen instead of covering it', (tester) async {
      await _phone(tester);
      final online = ValueNotifier<bool>(false);
      addTearDown(online.dispose);
      const content = ValueKey('content');
      await tester.pumpWidget(
        SingleScreenApp(
          locale: _ko,
          pageKey: 'offline-layout-test',
          child: OfflineLayout(
            online: online,
            child: const SizedBox.expand(key: content),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final banner = tester.getRect(find.byKey(const ValueKey('offline-banner')));
      final screen = tester.getRect(find.byKey(content));
      expect(screen.top, greaterThanOrEqualTo(banner.bottom));

      online.value = true;
      await tester.pumpAndSettle();
      expect(tester.getRect(find.byKey(content)).top, 0);
    });
  });
}
