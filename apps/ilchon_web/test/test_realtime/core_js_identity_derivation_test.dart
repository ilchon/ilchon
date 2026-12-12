@Tags(['web'])
@TestOn('browser')
library;

import 'dart:async';
import 'dart:js_interop';

import 'package:flutter_test/flutter_test.dart';
import 'package:ilchon_core/ilchon_core.dart';
import 'package:ilchon_web/adapters/core_js/core_js_bindings.dart';
import 'package:ilchon_web/adapters/core_js/core_js_identity_derivation.dart';
import 'package:web/web.dart' as web;

// The NIP-06 vector-1 words under ilchon account 4242 and their public key (core_js/src/seed/index.ts:66), the same pair `core_js_envelope_test.dart` pins.
const _words = 'leader monkey parrot ring guide accident before fence cannon height naive bean';
const _pubkey = 'd13ce3936b2f4925c59422feaff22eda09467fe1fe706699bb443f2c893a22fb';

Future<void> _loadBundle() {
  final done = Completer<void>();
  final script = web.HTMLScriptElement()
    ..src = '/core_js.js'
    ..onload = ((web.Event _) => done.complete()).toJS
    ..onerror = ((web.Event _) => done.completeError(StateError('missing /core_js.js: run pnpm build:core-js'))).toJS;
  web.document.head!.append(script);
  return done.future;
}

void main() {
  late CoreJsIdentityDerivation derivation;

  setUpAll(() async {
    await _loadBundle();
    final loaded = await CoreJsBindings.load();
    expect(loaded, isA<CoreJsOk<CoreJsBindings>>());
    derivation = CoreJsIdentityDerivation((loaded as CoreJsOk<CoreJsBindings>).value);
  });

  test('the 12 words give the pinned public key, also when typed untidily', () async {
    expect(await derivation.pubkeyOf(_words), const Ok<String, IdentityFailure>(_pubkey));
    expect(await derivation.pubkeyOf('  ${_words.toUpperCase()}\n'), const Ok<String, IdentityFailure>(_pubkey));
  });

  test('words that are not a phrase of 12 listed words are badWords', () async {
    expect(
      await derivation.pubkeyOf('leader monkey parrot'),
      const Err<String, IdentityFailure>(IdentityFailure.badWords),
    );
    expect(await derivation.pubkeyOf(''), const Err<String, IdentityFailure>(IdentityFailure.badWords));
  });
}
