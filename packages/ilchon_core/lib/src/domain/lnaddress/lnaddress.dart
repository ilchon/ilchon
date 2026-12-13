/// Paying a lightning address: reading the address, and the rules an amount and an invoice must meet.
/// Pure: nothing here knows the LNURL-pay wire format. The requests and their answers are read in the
/// application codecs, which ask these rules.
///
/// ```dart
/// final address = parseLnAddress(typed);
/// if (address == null) return showNotAnAddress();
///
/// final amount = validateLnurlAmount(sats, minMsat: terms.minMsat, maxMsat: terms.maxMsat);
/// if (amount.failure != null) return explain(amount.failure!);
///
/// final invoice = verifyLnurlInvoice(pr, askedMsat: amount.amountMsat, metadata: terms.metadata, now: now);
/// ```
library;

export 'address.dart';
export 'host.dart';
export 'policy.dart';
