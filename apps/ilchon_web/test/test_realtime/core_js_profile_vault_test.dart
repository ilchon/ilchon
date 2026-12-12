@Tags(['web'])
@TestOn('browser')
library;

import 'dart:convert';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:flutter_test/flutter_test.dart';
import 'package:ilchon_core/ilchon_core.dart';
import 'package:ilchon_testkit/ilchon_testkit.dart';
import 'package:ilchon_web/adapters/core_js/core_js_bindings.dart';
import 'package:ilchon_web/adapters/core_js/core_js_profile_vault.dart';

JSObject _ok(JSAny? value) => JSObject()
  ..setProperty('ok'.toJS, true.toJS)
  ..setProperty('value'.toJS, value);

void main() {
  for (final marker in [true, false, null]) {
    test('LockSession.open checks the core_js replacement marker ($marker)', () async {
      final api = JSObject()
        ..setProperty(
          'metaGet'.toJS,
          ((JSString name) => Future.value(
            _ok(name.toDart == 'replaced' && marker != null ? utf8.encode(jsonEncode(marker)).toJS : null),
          ).toJS).toJS,
        )
        ..setProperty(
          'vaultStatus'.toJS,
          (() => Future.value(_ok('{"choice":{"kind":"pin"},"waitUntil":0}'.toJS)).toJS).toJS,
        );
      final opening = LockSession.open(
        vault: CoreJsProfileVault(CoreJsBindings.fromApi(api)),
        clock: VirtualClock(const Instant(1000000)),
        page: () => (hidden: false, focused: true, blurCovers: false),
      );

      if (marker == true) {
        await expectLater(
          opening,
          throwsA(isA<VaultException>().having((e) => e.failure.code, 'failure code', 'replaced')),
        );
      } else {
        final lock = await opening;
        addTearDown(lock.dispose);
        expect(lock.state, isA<Locked>());
      }
    });
  }
}
