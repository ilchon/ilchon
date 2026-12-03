import '../shared/instant.dart';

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
}

/// What the answers so far lead to.
final class LnurlJudgement {
  /// A judgement after asking [requests].
  const LnurlJudgement(this.requests, {this.invoice, this.failure});

  /// The URLs to ask, in order, as far as the answers given lead.
  final List<String> requests;

  /// The invoice to pay.
  final String? invoice;

  /// Why there is none, when something failed.
  final LnurlFailure? failure;
}

/// Judges the answers for paying [sats] to [address], or, when [sats] is null, for whether [address] can
/// be paid. [first] and [second] are the bodies of the two answers, null for a request that failed or was
/// not made. [now] decides whether the invoice has expired.
LnurlJudgement judgeLnurl(String address, int? sats, String? first, String? second, Instant now) =>
    throw UnimplementedError();
