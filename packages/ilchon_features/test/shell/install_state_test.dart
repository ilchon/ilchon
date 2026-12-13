import 'package:flutter_test/flutter_test.dart';
import 'package:ilchon_features/shell/install/install_state.dart';

const iphone = 'iPhone';
const android = 'Android';
const macintosh = 'Macintosh';
const linux = 'X11; Linux';

const inAppMarkers = [
  'KAKAOTALK',
  'NAVER',
  'Instagram',
  'FBAN',
  'FBAV',
  'Line/',
  '; wv)',
  'YJApp',
  'Twitter',
  'TikTok',
  'musical_ly',
  'Bytedance',
  'Snapchat',
  'LinkedInApp',
  'DaumApps',
  'everytimeApp',
];

void main() {
  test('INS-01 not installed in browser with navigator.standalone=false', () {
    expect(resolveInstallState((displayMode: 'browser', navigatorStandalone: false)), (installed: false));
  });

  test('INS-02 installed in browser with navigator.standalone=true', () {
    expect(resolveInstallState((displayMode: 'browser', navigatorStandalone: true)), (installed: true));
  });

  test('INS-03 installed in standalone with navigator.standalone=false', () {
    expect(resolveInstallState((displayMode: 'standalone', navigatorStandalone: false)), (installed: true));
  });

  test('INS-04 installed in standalone with navigator.standalone=true', () {
    expect(resolveInstallState((displayMode: 'standalone', navigatorStandalone: true)), (installed: true));
  });

  test('INS-05 not installed in fullscreen with navigator.standalone=false', () {
    expect(resolveInstallState((displayMode: 'fullscreen', navigatorStandalone: false)), (installed: false));
  });

  test('INS-06 installed in fullscreen with navigator.standalone=true', () {
    expect(resolveInstallState((displayMode: 'fullscreen', navigatorStandalone: true)), (installed: true));
  });

  test('INS-07 not installed in minimal-ui with navigator.standalone=false', () {
    expect(resolveInstallState((displayMode: 'minimal-ui', navigatorStandalone: false)), (installed: false));
  });

  test('INS-08 installed in minimal-ui with navigator.standalone=true', () {
    expect(resolveInstallState((displayMode: 'minimal-ui', navigatorStandalone: true)), (installed: true));
  });

  test('INS-09 iOS devices and in-app browser markers', () {
    expect(classifyDevice(iphone, 0), (platform: Platform.ios, phone: true));
    expect(classifyDevice('iPad', 0), (platform: Platform.ios, phone: true));
    expect(classifyDevice('iPod', 0).platform, Platform.ios);
    expect(isInAppBrowser(iphone), isFalse);
    for (final marker in inAppMarkers) {
      expect(isInAppBrowser('$iphone $marker'), isTrue, reason: marker);
    }
  });

  test('INS-10 Android phone bypasses the phone gate', () {
    expect(classifyDevice(android, 0), (platform: Platform.android, phone: true));
    expect(needsPhoneGate(android, 0, 'example.test'), isFalse);
  });

  test('INS-11 touch Macintosh is iOS', () {
    expect(classifyDevice(macintosh, 5), (platform: Platform.ios, phone: true));
  });

  test('INS-12 Macintosh with one touch point and Windows are desktop', () {
    expect(classifyDevice(macintosh, 1), (platform: Platform.desktop, phone: false));
    expect(classifyDevice('Windows', 0), (platform: Platform.desktop, phone: false));
  });

  test('INS-13 touch X11 Linux is Android', () {
    expect(classifyDevice(linux, 5), (platform: Platform.android, phone: true));
  });

  test('INS-14 non-touch X11 Linux needs the gate outside dev hosts', () {
    expect(classifyDevice(linux, 0), (platform: Platform.desktop, phone: false));
    expect(needsPhoneGate(linux, 0, 'example.test'), isTrue);
    for (final host in ['localhost', '127.0.0.1', '[::1]', 'app.localhost', 'LOCALHOST', 'App.LocalHost']) {
      expect(needsPhoneGate(linux, 0, host), isFalse, reason: host);
    }
  });

  test('INS-15 iOS, Android and post-install guidance', () {
    final iosPlatform = classifyDevice(iphone, 0).platform;
    final androidPlatform = classifyDevice(android, 0).platform;
    for (final hasPrompt in [false, true]) {
      final iosGuidance = resolveInstallGuidance(platform: iosPlatform, hasDeferredPrompt: hasPrompt, installed: false);
      expect(iosGuidance.showShareToAddToHomeScreen, isTrue);
      expect(iosGuidance.showOpenAsWebApp, isTrue);
      expect(iosGuidance.showAndroidMenu, isFalse);
      expect(iosGuidance.showInstallButton, isFalse);
      expect(iosGuidance.homeScreenMessage, isNull);
      expect(iosGuidance.homeScreenMessageEnglish, isNull);

      final androidGuidance = resolveInstallGuidance(
        platform: androidPlatform,
        hasDeferredPrompt: hasPrompt,
        installed: false,
      );
      expect(androidGuidance.showAndroidMenu, isTrue);
      expect(androidGuidance.showInstallButton, hasPrompt);
      expect(androidGuidance.homeScreenMessage, isNull);
      expect(androidGuidance.homeScreenMessageEnglish, isNull);

      for (final platform in [iosPlatform, androidPlatform]) {
        final installedGuidance = resolveInstallGuidance(
          platform: platform,
          hasDeferredPrompt: hasPrompt,
          installed: true,
        );
        expect(installedGuidance.showShareToAddToHomeScreen, isFalse);
        expect(installedGuidance.showOpenAsWebApp, isFalse);
        expect(installedGuidance.showAndroidMenu, isFalse);
        expect(installedGuidance.showInstallButton, isFalse);
        expect(installedGuidance.homeScreenMessage, '홈 화면에서 열어 주세요');
        expect(installedGuidance.homeScreenMessageEnglish, 'Open it from your home screen');
      }
    }
  });

  test('INS-16 build overrides for deploy, test and dev', () {
    for (final installed in [false, true]) {
      final cases = [
        (tokens: null, expected: installed, lock: true),
        (tokens: 'unknown', expected: installed, lock: true),
        (tokens: 'standalone', expected: true, lock: true),
        (tokens: 'browser', expected: false, lock: true),
        (tokens: 'nolock', expected: installed, lock: false),
        (tokens: 'standalone,nolock', expected: true, lock: false),
        (tokens: 'nolock,standalone', expected: true, lock: false),
        (tokens: 'standalone,browser', expected: installed, lock: true),
        (tokens: 'unknown,standalone', expected: true, lock: true),
      ];
      for (final entry in cases) {
        expect(resolveBuildOverride(build: InstallBuild.test, installed: installed, testTokens: entry.tokens), (
          installed: entry.expected,
          lockEnabled: entry.lock,
          skipGate: false,
        ), reason: 'installed=$installed, ilchon_test=${entry.tokens}');
      }

      final deployExpected = (installed: installed, lockEnabled: true, skipGate: false);
      expect(resolveBuildOverride(build: InstallBuild.deploy, installed: installed), deployExpected);
      expect(
        resolveBuildOverride(
          build: InstallBuild.deploy,
          installed: installed,
          testTokens: installed ? 'browser,nolock' : 'standalone,nolock',
        ),
        deployExpected,
      );
      for (final queryProfile in ['a', 'b']) {
        expect(
          resolveBuildOverride(build: InstallBuild.deploy, installed: installed, queryProfile: queryProfile),
          deployExpected,
          reason: 'installed=$installed, p=$queryProfile',
        );
      }
      expect(resolveBuildOverride(build: InstallBuild.dev, installed: installed).skipGate, isTrue);
    }
  });
}
