import 'package:flutter/widgets.dart';
import 'package:ilchon_core/ilchon_core.dart' hide BuildKind;
import 'package:ilchon_core/ilchon_core.dart' as storage show BuildKind;
import 'package:ilchon_features/ilchon_features.dart';
import 'package:web/web.dart' as web;

import 'adapters/activation_web.dart';
import 'adapters/backup_file_web.dart';
import 'adapters/clock_web.dart';
import 'adapters/core_js/core_js_bindings.dart';
import 'adapters/core_js/core_js_identity_derivation.dart';
import 'adapters/core_js/core_js_lock_store.dart';
import 'adapters/core_js/core_js_private_record_store.dart';
import 'adapters/core_js/core_js_profile_vault.dart';
import 'adapters/deploy_network_web.dart';
import 'adapters/deploy_profile.dart';
import 'adapters/entropy_web.dart';
import 'adapters/history_web.dart';
import 'adapters/http_web.dart';
import 'adapters/locks_web.dart';
import 'adapters/mdk_support_log.dart';
import 'adapters/online_web.dart';
import 'adapters/page_web.dart';
import 'adapters/persist_web.dart';
import 'adapters/push_web_noop.dart';
import 'adapters/service_worker_web.dart';
import 'adapters/signer_web.dart';
import 'adapters/theme_pref_web.dart';
import 'app_composition.dart';
import 'build_kind.dart';
import 'connect/qr_camera_web.dart';
import 'demo/demo_core.dart';
import 'demo/demo_qr_camera.dart';
import 'demo/demo_rates.dart';
import 'install_gate.dart';

WebProfileLock? _profileLock;
CoreJsBindings? _bindings;

/// Custom migration settings for storage format tests.
typedef DomainStorageOptions = ({
  int target,
  Map<int, Migration> registry,
  Future<void> Function(MigrationStage) onStage,
  Future<void> Function(LockStore, SecureKv) onReady,
});

/// The shell's current lock state, for starting the core after the storage gate.
bool get profileLockHeld => _profileLock?.lockHeld ?? false;

/// Starts the web app with the selected build profile.
Future<void> runIlchon(
  BuildKind buildKind, {
  MessagingNetwork Function(PeerId)? networkForIdentity,
  PushPort? push,
  void Function(Widget) showApp = runApp,
  IlchonThemeController? themeController,
}) => buildKind == BuildKind.deploy
    ? runDeployIlchon(
        networkForIdentity: networkForIdentity,
        push: push,
        showApp: showApp,
        themeController: themeController,
      )
    : _runIlchon(
        buildKind,
        push: push,
        showApp: showApp,
        demoForClock: _demoPorts,
        previewOverride: (installed) => skipInstallForPreview(buildKind, Uri.base, installed),
        theme: themeController,
      );

/// Starts the deployment build through an entry point the compiler can tree-shake independently.
Future<void> runDeployIlchon({
  MessagingNetwork Function(PeerId)? networkForIdentity,
  PushPort? push,
  void Function(Widget) showApp = runApp,
  DomainStorageOptions? domainStorage,
  IlchonThemeController? themeController,
}) {
  if (networkForIdentity != null) {
    return _runIlchon(
      BuildKind.deploy,
      push: push,
      showApp: showApp,
      theme: themeController,
      open: (theme) => _openWebPorts(BuildKind.deploy, domainStorage: domainStorage, themeController: theme),
      networkForIdentity: (peer, _) => networkForIdentity(peer),
    );
  }
  registerServiceWorkerAfterFirstFrame();
  late WebDeployNetwork network;
  final supportLog = MdkSupportLog(const WebClock());
  return _runIlchon(
    BuildKind.deploy,
    push: push,
    showApp: showApp,
    theme: themeController,
    open: (theme) => _openWebPorts(
      BuildKind.deploy,
      domainStorage: domainStorage,
      onNetworkReady: (ready) => network = ready,
      supportLog: supportLog,
      themeController: theme,
    ),
    prepareNetwork: () => network.prepare(),
    networkForIdentity: (peer, session) => network.openForIdentity(peer, session),
    supportLog: supportLog,
  );
}

Future<void> _runIlchon(
  BuildKind buildKind, {
  required PushPort? push,
  required void Function(Widget) showApp,
  Future<Result<AppPorts, Widget>> Function(IlchonThemeController)? open,
  DeployNetworkFactory? networkForIdentity,
  Future<void> Function()? prepareNetwork,
  MdkSupportLog? supportLog,
  DemoPorts Function(Clock)? demoForClock,
  bool Function(bool installed)? previewOverride,
  IlchonThemeController? theme,
}) async {
  WidgetsFlutterBinding.ensureInitialized();
  final themeController = theme ?? createWebThemeController();
  final preview = buildKind == BuildKind.deploy ? null : await _previewApp(Uri.base, themeController);
  if (preview != null) {
    showApp(preview);
    return;
  }
  final install = await passInstallGate(
    Uri.base,
    previewOverride: previewOverride,
    loadQrEncode: _loadQrEncode,
    themeController: themeController,
    allowBrowserContinue: buildKind != BuildKind.deploy,
  );
  if (install == null) return;
  final app = await composeIlchon(
    buildKind,
    open: () => open?.call(themeController) ?? _openWebPorts(buildKind, themeController: themeController),
    themeController: themeController,
    reloadPage: reloadPage,
    http: buildKind == BuildKind.deploy ? const HttpWeb() : null,
    push: push ?? const UnsupportedPushWeb(),
    networkForIdentity: networkForIdentity,
    prepareNetwork: prepareNetwork,
    storagePersistence: install.installed ? WebStoragePersistence(web.window.navigator) : null,
    supportLog: supportLog,
    demoForClock: demoForClock,
    onLockReady: wirePageEvents,
    backupFileTransfer: const WebBackupFileTransfer(),
    screens: (dispatch, clock) => appScreens(
      dispatch,
      openLink: (uri) => openWalletLink(uri, clock),
      qrCamera: _qrCamera(_bindings!, clock, buildKind, Uri.base),
    ),
  );
  showApp(app);
}

DemoPorts _demoPorts(Clock clock) => (core: DemoCore(clock), backupSearch: DemoBackupSearch(), rates: demoRates);

Future<Result<AppPorts, Widget>> _openWebPorts(
  BuildKind buildKind, {
  void Function(WebDeployNetwork)? onNetworkReady,
  DomainStorageOptions? domainStorage,
  MdkSupportLog? supportLog,
  IlchonThemeController? themeController,
}) async {
  final profileLock = _profileLock = WebProfileLock(namespace: profileLockNamespace(buildKind, Uri.base));
  final acquired = await profileLock.acquire();
  if (acquired case Err<void, NetFailure>(:final error)) {
    return Err(
      error == NetFailure.profileOpenElsewhere
          ? SingleTabBlockedApp(onReload: reloadPage, themeController: themeController, locale: const Locale('ko'))
          : StartFailedApp(
              failure: StartFailure.engine,
              log: 'start-failure: ${error.name}',
              onReload: reloadPage,
              themeController: themeController,
              locale: const Locale('ko'),
            ),
    );
  }
  final loaded = await CoreJsBindings.load();
  if (loaded is! CoreJsOk<CoreJsBindings>) {
    return Err(
      StartFailedApp(
        failure: StartFailure.engine,
        log: 'start-failure: engine',
        onReload: reloadPage,
        themeController: themeController,
        locale: const Locale('ko'),
      ),
    );
  }
  if (!profileLock.lockHeld) {
    return Err(
      StartFailedApp(
        failure: StartFailure.engine,
        log: 'start-failure: lockLost',
        onReload: reloadPage,
        themeController: themeController,
        locale: const Locale('ko'),
      ),
    );
  }
  final bindings = _bindings = loaded.value;
  const clock = WebClock();
  final entropy = WebEntropy();
  onNetworkReady?.call(
    WebDeployNetwork(
      assets: Uri.parse(web.document.baseURI).resolve('mdk/'),
      lock: profileLock,
      signer: SignerWeb(bindings),
      clock: clock,
      entropy: entropy,
      supportLog: supportLog,
    ),
  );

  final lockStore = CoreJsLockStore(bindings);
  final target = domainStorage?.target ?? domainSchema;
  return Ok((
    vault: CoreJsProfileVault(bindings, schema: target),
    storageFormat: buildKind == BuildKind.deploy
        ? ProfileStorageFormat(
            lock: lockStore,
            config: BootConfig(build: domainStorage == null ? storage.BuildKind.deploy : storage.BuildKind.test),
            target: target,
            registry: domainStorage?.registry,
            onStage: domainStorage?.onStage,
            onReady: domainStorage == null ? null : (kv) => domainStorage.onReady(lockStore, kv),
          )
        : null,
    recordStoreFor: (_) => CoreJsPrivateRecordStore(bindings),
    clock: clock,
    entropy: entropy,
    derivation: CoreJsIdentityDerivation(bindings),
    page: readPage,
    lockHeld: () => profileLock.lockHeld,
    history: WebHistory(),
    activation: WebActivationClock(clock),
    qrEncode: (text) => _encodeQr(bindings, text),
    online: _forcedOffline(buildKind, Uri.base) ? ValueNotifier<bool>(false) : watchOnline(),
  ));
}

/// `?offline=1` shows the offline notice in a dev build, so it can be looked at without going offline.
bool _forcedOffline(BuildKind buildKind, Uri page) =>
    buildKind != BuildKind.deploy && page.queryParameters['offline'] == '1';

QrCamera _qrCamera(CoreJsBindings bindings, Clock clock, BuildKind buildKind, Uri page) =>
    switch (buildKind == BuildKind.deploy ? null : page.queryParameters['qr']) {
      'success' => DemoQrCamera(clock, DemoQrOutcome.success),
      'denied' => DemoQrCamera(clock, DemoQrOutcome.denied),
      _ => WebQrCamera(bindings),
    };

Future<QrEncode?> _loadQrEncode() async => switch (await CoreJsBindings.load()) {
  CoreJsOk(:final value) => (String text) => _encodeQr(value, text),
  CoreJsFailure() => null,
};

List<List<bool>> _encodeQr(CoreJsBindings bindings, String text) => switch (bindings.qrModules(text)) {
  CoreJsOk(:final value) => value,
  CoreJsFailure() => const [],
};

/// What a dev build shows instead of the app when the page asks for it, so every screen outside the app can be
/// looked at: `?startFailed=<name>`, `?gate=install|installIos|phoneOnly|inApp` and `?crash=1`.
Future<Widget?> _previewApp(Uri page, IlchonThemeController themeController) async {
  final query = page.queryParameters;
  final failure = StartFailure.values.where((failure) => failure.name == query['startFailed']).firstOrNull;
  if (failure != null) {
    return StartFailedApp(
      failure: failure,
      log: 'start-failure: ${failure.name}',
      onReload: reloadPage,
      onReset: () async {},
      themeController: themeController,
      locale: const Locale('ko'),
    );
  }
  final gate = switch (query['gate']) {
    'install' => InstallScreenKind.androidInstall,
    'installIos' => InstallScreenKind.iosAddToHome,
    'phoneOnly' => InstallScreenKind.phoneOnly,
    'inApp' => InstallScreenKind.inAppBrowser,
    _ => null,
  };
  if (gate != null) {
    return InstallGuidanceApp(
      kind: gate,
      link: page.replace(queryParameters: const {}).toString(),
      onContinue: () {},
      onInstall: () {},
      qrEncode: gate == InstallScreenKind.phoneOnly ? await _loadQrEncode() : null,
      themeController: themeController,
      locale: const Locale('ko'),
    );
  }
  if (query['crash'] == '1') return CrashPreviewApp(themeController: themeController, locale: const Locale('ko'));
  return null;
}
