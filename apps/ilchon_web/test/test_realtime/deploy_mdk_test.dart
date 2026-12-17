@Tags(['web'])
@TestOn('browser')
library;

import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:flutter_test/flutter_test.dart';
import 'package:ilchon_core/ilchon_core.dart' hide BuildKind;
import 'package:ilchon_core/ilchon_core.dart' as storage show BuildKind;
import 'package:ilchon_features/ilchon_features.dart';
import 'package:ilchon_marmot_host/ilchon_marmot_host.dart';
import 'package:ilchon_testkit/ilchon_testkit.dart';
import 'package:ilchon_web/adapters/activation_web.dart';
import 'package:ilchon_web/adapters/clock_web.dart';
import 'package:ilchon_web/adapters/core_js/core_js_bindings.dart';
import 'package:ilchon_web/adapters/core_js/core_js_identity_derivation.dart';
import 'package:ilchon_web/adapters/core_js/core_js_lock_store.dart';
import 'package:ilchon_web/adapters/core_js/core_js_profile_vault.dart';
import 'package:ilchon_web/adapters/deploy_network_web.dart';
import 'package:ilchon_web/adapters/history_web.dart';
import 'package:ilchon_web/adapters/locks_web.dart';
import 'package:ilchon_web/adapters/session_image.dart';
import 'package:ilchon_web/adapters/session_messaging.dart';
import 'package:ilchon_web/adapters/signer_web.dart';
import 'package:ilchon_web/app_composition.dart';
import 'package:ilchon_web/build_kind.dart';
import 'package:web/web.dart' as web;

Future<void> _loadScript(String path) {
  final loaded = Completer<void>();
  final script = web.HTMLScriptElement()
    ..src = path
    ..onload = ((web.Event _) => loaded.complete()).toJS
    ..onerror = ((web.Event _) => loaded.completeError(StateError('missing test script: $path'))).toJS;
  web.document.head!.append(script);
  return loaded.future;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('deploy composition uses the release session when available and persists it in the vault', () async {
    const words = 'abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon about';
    final lock = WebProfileLock(namespace: 'deploy-mdk-test');
    expect(await lock.acquire(), const Ok<void, NetFailure>(null));
    await _loadScript('/core_js.js');
    final bindings = (await CoreJsBindings.load() as CoreJsOk<CoreJsBindings>).value;
    await _loadScript('/test_realtime/support/record_relay.js');
    final relay = globalContext.getProperty<JSObject>('u7aRecordRelay'.toJS);
    addTearDown(() => relay.callMethod<JSAny?>('restore'.toJS));
    relay.setProperty('available'.toJS, false.toJS);
    final vault = CoreJsProfileVault(bindings);
    final lockStore = CoreJsLockStore(bindings);
    addTearDown(vault.wipe);
    const clock = WebClock();
    final entropy = SeededEntropy('deploy-mdk-test');
    final records = MemoryRelay(clock);
    final mdk = WebDeployNetwork(
      assets: Uri.base.resolve('/mdk/'),
      lock: lock,
      signer: SignerWeb(bindings),
      clock: clock,
      entropy: entropy,
    );
    addTearDown(mdk.dispose);

    late RealCore core;
    MessagingNetwork? activeNetwork;
    late VaultSession? Function() activeVaultSession;
    final app = await composeIlchon(
      BuildKind.deploy,
      open: () async => Ok((
        vault: vault,
        storageFormat: ProfileStorageFormat(
          lock: lockStore,
          config: const BootConfig(build: storage.BuildKind.deploy),
        ),
        recordStoreFor: (peer) => records.records(peer ?? PeerId(List.filled(64, '0').join())),
        clock: clock,
        entropy: entropy,
        derivation: CoreJsIdentityDerivation(bindings),
        page: () => (hidden: false, focused: true, blurCovers: false),
        lockHeld: () => lock.lockHeld,
        history: WebHistory(),
        activation: WebActivationClock(clock),
        qrEncode: (_) => const [],
        online: null,
      )),
      reloadPage: () => fail('unexpected reload'),
      prepareNetwork: mdk.prepare,
      networkForIdentity: (peer, session) async {
        activeVaultSession = session;
        return activeNetwork = await mdk.openForIdentity(peer, session);
      },
      onLockReady: (lock, realCore) {
        core = realCore!;
        addTearDown(lock.dispose);
        addTearDown(core.dispose);
      },
    );
    expect(app, isNot(isA<StartFailedApp>()));
    expect(core.boot.current, CoreBoot.setup);
    expect(activeNetwork, isNull);

    expect(await core.createIdentityFromWords(words, pin: '482915'), const Ok<void, CoreFailure>(null));
    expect(core.boot.current, CoreBoot.ready);
    expect(await lockStore.readSchema(), encodeRecord('meta:schema', domainSchema));
    final network = activeNetwork!;
    expect(network.status.myOpen, 0);
    final kv = activeVaultSession()!.kv;
    expect(await kv.get('id:record'), isNotNull);
    final module = await importModule(Uri.base.resolve('/mdk/ilchon_mdk_wasm.js').toString().toJS).toDart;
    if (module.getProperty<JSAny?>('BrowserSession'.toJS) != null) {
      expect(network, isA<SessionMessaging>());
      expect(await kv.get(SessionImageStore.imageKey), isNotEmpty);
      expect(await kv.get(SessionImageStore.slotKey), isNotEmpty);
      expect(await network.rooms(), isEmpty);
      return;
    }
    expect(await kv.get(SessionImageStore.imageKey), isNull);
    if (network is! MarmotNetwork) fail('Expected the legacy network for a facade without browser sessions');
    expect(network.identity.unlocked, isTrue);
    expect(await network.store.get('id:record'), isNotNull);

    final engine = await network.factory.create();
    addTearDown(() => engine.call('close', '{}'));
    final info = FacadeBoundary.parseOutput('info', await engine.call('info', '{}'));
    expect(info.ok, isTrue);
    expect(info.value, containsPair('facade_api', '1.1'));
  });
}
