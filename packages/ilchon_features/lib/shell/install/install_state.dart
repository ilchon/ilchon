typedef InstallSignals = ({String displayMode, bool navigatorStandalone});
typedef InstallState = ({bool installed});

enum Platform { ios, android, desktop }

typedef DeviceState = ({Platform platform, bool phone});

typedef InstallGuidance = ({
  bool showShareToAddToHomeScreen,
  bool showOpenAsWebApp,
  bool showAndroidMenu,
  bool showInstallButton,
  String? homeScreenMessage,
  String? homeScreenMessageEnglish,
});

enum InstallBuild { deploy, test, dev }

typedef BuildOverride = ({bool installed, bool lockEnabled, bool skipGate});

InstallState resolveInstallState(InstallSignals signals) =>
    (installed: signals.displayMode == 'standalone' || signals.navigatorStandalone);

final _iosPattern = RegExp('iPhone|iPad|iPod');
final _touchDesktopIosPattern = RegExp('Macintosh');
final _androidPattern = RegExp('Android');
final _touchDesktopAndroidPattern = RegExp('X11; Linux');
final _inAppBrowserPattern = RegExp(
  'KAKAOTALK|NAVER|Instagram|FBAN|FBAV|Line/|; wv\\)'
  '|YJApp|Twitter|TikTok|musical_ly|Bytedance|Snapchat|LinkedInApp|DaumApps|everytimeApp',
);

DeviceState classifyDevice(String userAgent, int touchPoints) {
  final hasTouch = touchPoints > 1;
  if (_iosPattern.hasMatch(userAgent) || (_touchDesktopIosPattern.hasMatch(userAgent) && hasTouch)) {
    return (platform: Platform.ios, phone: true);
  }
  if (_androidPattern.hasMatch(userAgent) || (_touchDesktopAndroidPattern.hasMatch(userAgent) && hasTouch)) {
    return (platform: Platform.android, phone: true);
  }
  return (platform: Platform.desktop, phone: false);
}

bool isInAppBrowser(String userAgent) => _inAppBrowserPattern.hasMatch(userAgent);

bool _isDevHost(String hostname) {
  final host = hostname.toLowerCase();
  return host == 'localhost' || host == '127.0.0.1' || host == '[::1]' || host.endsWith('.localhost');
}

bool needsPhoneGate(String userAgent, int touchPoints, String hostname) =>
    !classifyDevice(userAgent, touchPoints).phone && !_isDevHost(hostname);

InstallGuidance resolveInstallGuidance({
  required Platform platform,
  required bool hasDeferredPrompt,
  required bool installed,
}) {
  final isMobile = platform != Platform.desktop;
  if (installed && isMobile) {
    return (
      showShareToAddToHomeScreen: false,
      showOpenAsWebApp: false,
      showAndroidMenu: false,
      showInstallButton: false,
      homeScreenMessage: '홈 화면에서 열어 주세요',
      homeScreenMessageEnglish: 'Open it from your home screen',
    );
  }
  return (
    showShareToAddToHomeScreen: platform == Platform.ios,
    showOpenAsWebApp: platform == Platform.ios,
    showAndroidMenu: platform == Platform.android,
    showInstallButton: platform == Platform.android && hasDeferredPrompt,
    homeScreenMessage: null,
    homeScreenMessageEnglish: null,
  );
}

BuildOverride resolveBuildOverride({
  required InstallBuild build,
  required bool installed,
  String? testTokens,
  String? queryProfile,
}) {
  switch (build) {
    case InstallBuild.dev:
      return (installed: installed, lockEnabled: true, skipGate: true);
    case InstallBuild.deploy:
      return (installed: installed, lockEnabled: true, skipGate: false);
    case InstallBuild.test:
      final tokens = (testTokens ?? '').split(',').toSet();
      final forcesInstalled = tokens.contains('standalone');
      final forcesBrowser = tokens.contains('browser');
      return (
        installed: forcesInstalled == forcesBrowser ? installed : forcesInstalled,
        lockEnabled: !tokens.contains('nolock'),
        skipGate: false,
      );
  }
}
