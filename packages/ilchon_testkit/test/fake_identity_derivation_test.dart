import 'package:ilchon_core/ilchon_core.dart';
import 'package:ilchon_testkit/ilchon_testkit.dart';
import 'package:test/test.dart';

void main() {
  final first = Mnemonic.fromEntropy(SeededEntropy('first').bytes(16)).words.join(' ');
  final second = Mnemonic.fromEntropy(SeededEntropy('second').bytes(16)).words.join(' ');

  test('the same words give the same 64 hex digits and other words give another key', () async {
    final derivation = FakeIdentityDerivation();
    final a = await derivation.pubkeyOf(first);
    final again = await derivation.pubkeyOf('  ${first.toUpperCase()} ');
    final b = await derivation.pubkeyOf(second);

    expect(((a as Ok<String, IdentityFailure>).value), matches(RegExp(r'^[0-9a-f]{64}$')));
    expect((again as Ok<String, IdentityFailure>).value, a.value);
    expect((b as Ok<String, IdentityFailure>).value, isNot(a.value));
  });

  test('text that is not 12 words with a right checksum is badWords', () async {
    final result = await FakeIdentityDerivation().pubkeyOf('leader monkey parrot');
    expect((result as Err<String, IdentityFailure>).error, IdentityFailure.badWords);
  });

  test('failNext fails one call only', () async {
    final derivation = FakeIdentityDerivation()..failNext(IdentityFailure.cryptoFailed);
    final failed = await derivation.pubkeyOf(first);
    final next = await derivation.pubkeyOf(first);

    expect((failed as Err<String, IdentityFailure>).error, IdentityFailure.cryptoFailed);
    expect(next, isA<Ok<String, IdentityFailure>>());
    expect(derivation.wordsSeen, hasLength(2));
  });
}
