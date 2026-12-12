import 'package:crypto/crypto.dart';

import '../payments/payments.dart';
import '../shared/instant.dart';
import '../shared/web_text.dart';

/// The longest invoice text that is read at all.
const int maxLnurlInvoiceChars = 4096;

/// Why there is no invoice, or why an address cannot be paid.
enum LnurlFailureCode {
  /// The text is not an address that may be asked. Nothing is requested.
  badAddress,

  /// A request failed.
  unreachable,

  /// An answer is not one that can be paid.
  refused,

  /// The amount is outside what the receiver takes.
  range,

  /// The invoice is not the one asked for.
  mismatch,
}

/// A failed judgement.
final class LnurlFailure {
  /// A failure of kind [code].
  const LnurlFailure(this.code, {this.minSats, this.maxSats});

  /// What went wrong.
  final LnurlFailureCode code;

  /// The least the receiver takes, with [LnurlFailureCode.range].
  final int? minSats;

  /// The most the receiver takes, with [LnurlFailureCode.range].
  final int? maxSats;

  @override
  bool operator ==(Object other) =>
      other is LnurlFailure && other.code == code && other.minSats == minSats && other.maxSats == maxSats;

  @override
  int get hashCode => Object.hash(code, minSats, maxSats);
}

/// What a receiver takes: an amount from [minMsat] to [maxMsat] millisatoshis, described by [metadata].
final class LnurlPayTerms {
  /// Terms with the given bounds and description.
  const LnurlPayTerms({required this.minMsat, required this.maxMsat, required this.metadata});

  /// The least the receiver takes, in millisatoshis.
  final int minMsat;

  /// The most the receiver takes, in millisatoshis.
  final int maxMsat;

  /// The description text an invoice's description hash is over.
  final String metadata;

  @override
  bool operator ==(Object other) =>
      other is LnurlPayTerms && other.minMsat == minMsat && other.maxMsat == maxMsat && other.metadata == metadata;

  @override
  int get hashCode => Object.hash(minMsat, maxMsat, metadata);
}

/// `ceil(msat / 1000)` without adding in a target's floating point.
int ceilSatsFromMsat(int msat) => ((BigInt.from(msat) + BigInt.from(999)) ~/ BigInt.from(1000)).toInt();

/// `floor(msat / 1000)` without a target's floating point.
int floorSatsFromMsat(int msat) => (BigInt.from(msat) ~/ BigInt.from(1000)).toInt();

/// [sats] in millisatoshis, and a [LnurlFailureCode.range] failure when it is not a whole number of sats from
/// [minMsat] to [maxMsat]. The bounds in the failure are whole sats, rounded inwards: a receiver is never
/// asked for a sum it does not take.
({BigInt amountMsat, LnurlFailure? failure}) validateLnurlAmount(
  int sats, {
  required int minMsat,
  required int maxMsat,
}) {
  final asked = BigInt.from(sats) * BigInt.from(1000);
  if (sats < 1 || asked < BigInt.from(minMsat) || asked > BigInt.from(maxMsat)) {
    return (
      amountMsat: asked,
      failure: LnurlFailure(
        LnurlFailureCode.range,
        minSats: ceilSatsFromMsat(minMsat),
        maxSats: floorSatsFromMsat(maxMsat),
      ),
    );
  }
  return (amountMsat: asked, failure: null);
}

/// The invoice [pr] when it is the one asked for: not too long, a mainnet invoice for exactly [askedMsat],
/// with a description hash over [metadata] when it has one, and not about to expire at [now]. Null otherwise.
String? verifyLnurlInvoice(String pr, {required BigInt askedMsat, required String metadata, required Instant now}) {
  if (pr.length > maxLnurlInvoiceChars) return null;
  final invoice = decodeInvoice(pr);
  if (invoice == null || invoice.network != LnNetwork.mainnet || invoice.amountMsat != askedMsat) return null;
  final hash = invoice.descriptionHash;
  // Unpaired surrogates become U+FFFD in [webUtf8Encode], which is what the description hash is over.
  if (hash != null && hash != sha256.convert(webUtf8Encode(metadata)).toString()) return null;
  if (secondsLeft(invoice, now) <= expiringSoonSeconds) return null;
  return invoice.invoice;
}
