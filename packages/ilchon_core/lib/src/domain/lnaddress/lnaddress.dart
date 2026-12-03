/// Paying a lightning address: reading the address, and judging what the two LNURL-pay requests behind it
/// answer. Pure: the requests are made outside, and their bodies come in as text.
///
/// ```dart
/// final address = parseLnAddress(typed);
/// if (address == null) return showNotAnAddress();
///
/// // Without answers, the judgement names the first URL to ask. A body is null when the request failed.
/// var judged = judgeLnurl(address, sats, null, null, now);
/// final first = await get(judged.requests.single);
///
/// // With the first answer, it names the second URL, or says why there is none.
/// judged = judgeLnurl(address, sats, first, null, now);
/// if (judged.requests.length == 2) {
///   judged = judgeLnurl(address, sats, first, await get(judged.requests[1]), now);
/// }
///
/// final invoice = judged.invoice;
/// if (invoice != null) {
///   pay(invoice);
/// } else {
///   explain(judged.failure!);
/// }
/// ```
///
/// Passing null for `sats` only asks whether the address can be paid: one request, and a judgement with
/// neither invoice nor failure means it can.
library;

export 'address.dart';
export 'judge.dart';
