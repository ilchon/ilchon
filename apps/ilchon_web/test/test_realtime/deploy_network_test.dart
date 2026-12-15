@Tags(['web'])
@TestOn('browser')
library;

import 'dart:js_interop';

import 'package:flutter_test/flutter_test.dart';
import 'package:ilchon_core/ilchon_core.dart';
import 'package:ilchon_testkit/ilchon_testkit.dart';
import 'package:ilchon_web/adapters/core_js/core_js_bindings.dart';
import 'package:ilchon_web/adapters/deploy_network_web.dart';
import 'package:ilchon_web/adapters/locks_web.dart';
import 'package:ilchon_web/adapters/signer_web.dart';

void main() {
  const useTestRelays = String.fromEnvironment('ILCHON_TEST_RELAYS') != '';
  test('deploy selects the write and lookup relays in their configured order', () async {
    final adapter = WebDeployNetwork(
      assets: Uri.base.resolve('/mdk/'),
      lock: WebProfileLock(namespace: 'deploy-network-test'),
      signer: SignerWeb(CoreJsBindings.fromApi(JSObject())),
      clock: VirtualClock(const Instant(0)),
      entropy: SeededEntropy('deploy-network-test'),
    );
    addTearDown(adapter.dispose);
    final network = adapter.networkForIdentity(PeerId('a' * 64), () => null);

    const local = ['ws://127.0.0.1:17303', 'ws://127.0.0.1:17301', 'ws://127.0.0.1:17302'];
    expect(
      network.writeRelays,
      useTestRelays
          ? local
          : const [
              'wss://relay.coinos.io',
              'wss://nostr.mom',
              'wss://nostr.self-determined.de',
              'wss://relay.us.whitenoise.chat',
            ],
    );
    expect(network.lookupRelays, useTestRelays ? local : const ['wss://purplepag.es']);
  });
}
