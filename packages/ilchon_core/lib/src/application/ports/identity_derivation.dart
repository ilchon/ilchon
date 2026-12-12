import 'result.dart';

/// Why [IdentityDerivation.pubkeyOf] gave no key.
enum IdentityFailure {
  /// The text is not 12 listed words with a matching checksum.
  badWords,

  /// The key could not be computed on this device.
  cryptoFailed,
}

/// Turns the 12 words of an identity into its public key. The secret key stays with the implementation.
abstract interface class IdentityDerivation {
  /// The lower-case hex public key of the identity written by [words], or the reason there is none.
  Future<Result<String, IdentityFailure>> pubkeyOf(String words);
}
