import 'package:ilchon_core/ilchon_core.dart';

/// A stand-in for key derivation: the same words give the same 64 hex digits, other words give others.
/// Not a real key: use it only in tests.
final class FakeIdentityDerivation implements IdentityDerivation {
  /// Every text given to [pubkeyOf], in order.
  final List<String> wordsSeen = [];

  IdentityFailure? _failNext;

  /// Makes the next [pubkeyOf] fail with [failure].
  void failNext(IdentityFailure failure) => _failNext = failure;

  @override
  Future<Result<String, IdentityFailure>> pubkeyOf(String words) async {
    wordsSeen.add(words);
    final failure = _failNext;
    if (failure != null) {
      _failNext = null;
      return Err(failure);
    }
    if (!validate(words)) return const Err(IdentityFailure.badWords);
    return Ok(_digits(normalizeWords(words)));
  }
}

String _digits(String text) {
  final out = StringBuffer();
  var state = 0x811c9dc5;
  for (var block = 0; block < 8; block++) {
    for (final unit in '$block:$text'.codeUnits) {
      state = ((state ^ unit) * 0x01000193) & 0xffffffff;
    }
    out.write(state.toRadixString(16).padLeft(8, '0'));
  }
  return out.toString();
}
