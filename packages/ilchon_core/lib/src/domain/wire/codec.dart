import 'dart:convert';

import '../shared/currency.dart';
import '../shared/web_text.dart';
import 'messages.dart';

/// Reads the text of a received message.
///
/// Null when it is not a message: not JSON, not an object, without a textual `t`, or of a known kind with
/// a field missing or wrong. A kind this app does not know, and a [Hello] of a version above
/// [wireVersion], give [UnknownWire]. Fields a kind does not have are ignored, and so is white space after
/// the JSON.
WireMessage? decodeWire(String content) {
  final Object? raw;
  try {
    raw = jsonDecode(content);
  } on FormatException {
    return null;
  }
  if (raw is! Map<String, Object?>) return null;

  final t = raw['t'];
  if (t is! String) return null;

  return switch (t) {
    'hello' => _decodeHello(raw),
    'reads' => _decodeReads(raw),
    'offer' => _decodeOffer(raw),
    'withdraw' => _decodeWithdraw(raw),
    'chat' => _decodeChat(raw),
    'done' => _decodeDone(raw),
    // Decoded by another part of the app; this codec has no message class for it.
    'push' => null,
    _ => UnknownWire(t),
  };
}

/// The text of [m] without padding: JSON without white space, with the keys of each kind in a fixed order.
String encodeWire(WireMessage m) => switch (m) {
  Hello(:final code) => '{"t":"hello","v":$wireVersion,"code":${jsJsonString(code)}}',
  Reads(:final reads) => '{"t":"reads","reads":[${reads.map(jsJsonString).join(',')}]}',
  OfferMsg(:final notice) => _encodeOffer(notice),
  Withdraw(:final id, :final n) => '{"t":"withdraw","id":${jsJsonString(id)},"n":${jsNumberText(n.toDouble())}}',
  Chat(:final id, :final text) => '{"t":"chat","id":${jsJsonString(id)},"text":${jsJsonString(text)}}',
  Done(:final id, :final offerId, :final amountMinor, :final currency, :final unit) =>
    '{"t":"done","id":${jsJsonString(id)},"offerId":${jsJsonString(offerId)},'
        '"amountMinor":${jsNumberText(amountMinor.toDouble())},'
        '${_currencyFieldsJson(unit, currency)}}',
  UnknownWire() => throw ArgumentError.value(m, 'm', 'cannot encode an unknown wire message'),
};

String _currencyFieldsJson(OfferUnit unit, Currency currency) => switch (unit) {
  OfferUnit.fiat => '"currency":${jsJsonString(currency.code)}',
  OfferUnit.sats =>
    '"currency":"SATS"${currency == Currency.krw ? '' : ',"quoteCurrency":${jsJsonString(currency.code)}'}',
};

/// Encodes [notice] with keys and payment methods in canonical order so wire lengths stay predictable.
String _encodeOffer(WireOfferNotice notice) {
  final methods = [
    for (final method in PayMethod.values)
      if (notice.methods.contains(method)) jsJsonString(method.name),
  ].join(',');
  return '{"t":"offer","id":${jsJsonString(notice.id)},"n":${jsNumberText(notice.n.toDouble())},'
      '"side":${jsJsonString(notice.side.name)},${_currencyFieldsJson(notice.unit, notice.currency)},'
      '"amountMinor":${jsNumberText(notice.amountMinor.toDouble())},"feePct":${jsNumberText(notice.feePct.toDouble())},'
      '"methods":[$methods],"createdAt":${jsNumberText(notice.createdAt.toDouble())}}';
}

/// Decodes a `hello` message, preserving newer versions as [UnknownWire] so callers can tell the peer is newer.
WireMessage? _decodeHello(Map<String, Object?> raw) {
  final v = _finiteNum(raw['v']);
  if (v == null) return null;
  if (v == wireVersion) {
    final code = raw['code'];
    return code is String ? Hello(code) : null;
  }
  if (v > wireVersion) return UnknownWire('hello', v: v);
  return null;
}

/// Decodes a `reads` announcement, keeping unknown kind names so newer peers stay representable.
Reads? _decodeReads(Map<String, Object?> raw) {
  final list = raw['reads'];
  if (list is! List<Object?>) return null;
  final kinds = <String>{};
  for (final item in list) {
    if (item is! String) return null;
    kinds.add(item);
  }
  return Reads(kinds);
}

/// Decodes an `offer` notice without range checks; the receiver validates domain bounds separately.
OfferMsg? _decodeOffer(Map<String, Object?> raw) {
  final id = _recordId(raw['id']);
  final n = _finiteNum(raw['n']);
  final side = _parseSide(raw['side']);
  final unitAndCurrency = _parseUnitAndCurrency(raw['currency'], raw['quoteCurrency']);
  final amountMinor = _finiteNum(raw['amountMinor']);
  final feePct = _finiteNum(raw['feePct']);
  final methods = _parseMethods(raw['methods']);
  final createdAt = _finiteNum(raw['createdAt']);
  if (id == null ||
      n == null ||
      side == null ||
      unitAndCurrency == null ||
      amountMinor == null ||
      feePct == null ||
      methods == null ||
      createdAt == null) {
    return null;
  }
  return OfferMsg(
    WireOfferNotice(
      id: id,
      n: n,
      side: side,
      currency: unitAndCurrency.currency,
      amountMinor: amountMinor,
      feePct: feePct,
      methods: methods,
      createdAt: createdAt,
      unit: unitAndCurrency.unit,
    ),
  );
}

/// Decodes a `withdraw` notice without range checks on `n`.
Withdraw? _decodeWithdraw(Map<String, Object?> raw) {
  final id = _recordId(raw['id']);
  final n = _finiteNum(raw['n']);
  if (id == null || n == null) return null;
  return Withdraw(id: id, n: n);
}

/// Decodes a `chat` message.
Chat? _decodeChat(Map<String, Object?> raw) {
  final id = _recordId(raw['id']);
  final text = raw['text'];
  if (id == null || text is! String) return null;
  return Chat(id: id, text: text);
}

/// Decodes a `done` notice without range checks on `amountMinor`.
Done? _decodeDone(Map<String, Object?> raw) {
  final id = _recordId(raw['id']);
  final offerId = _recordId(raw['offerId']);
  final amountMinor = _finiteNum(raw['amountMinor']);
  final unitAndCurrency = _parseUnitAndCurrency(raw['currency'], raw['quoteCurrency']);
  if (id == null || offerId == null || amountMinor == null || unitAndCurrency == null) return null;
  return Done(
    id: id,
    offerId: offerId,
    amountMinor: amountMinor,
    currency: unitAndCurrency.currency,
    unit: unitAndCurrency.unit,
  );
}

/// Rejects overflowed JSON numbers (e.g. `1e999`) so every decoded number is finite across all targets.
num? _finiteNum(Object? value) => value is num && value.isFinite ? value : null;

/// Checks 32 lowercase hex characters by code unit to avoid regex newline edge cases.
RecordId? _recordId(Object? value) {
  if (value is! String || value.length != 32) return null;
  for (var i = 0; i < 32; i++) {
    final c = value.codeUnitAt(i);
    if (!((c >= 0x30 && c <= 0x39) || (c >= 0x61 && c <= 0x66))) return null;
  }
  return value;
}

/// Parses an exact wire side name. The string check comes first because dart2wasm traps on a switch with
/// string cases when the value is a number.
Side? _parseSide(Object? value) => value is String
    ? switch (value) {
        'buy' => Side.buy,
        'sell' => Side.sell,
        _ => null,
      }
    : null;

/// Parses an exact ISO 4217 currency code supported by this app.
Currency? _parseCurrency(Object? value) => value is String ? Currency.tryParse(value) : null;

/// Parses wire `currency` and optional `quoteCurrency` into `(unit, currency)`.
({OfferUnit unit, Currency currency})? _parseUnitAndCurrency(Object? rawCurrency, Object? rawQuote) {
  if (rawCurrency is String && rawCurrency == 'SATS') {
    if (rawQuote == null) return (unit: OfferUnit.sats, currency: Currency.krw);
    final quote = _parseCurrency(rawQuote);
    return quote == null ? null : (unit: OfferUnit.sats, currency: quote);
  }
  final fiat = _parseCurrency(rawCurrency);
  return fiat == null ? null : (unit: OfferUnit.fiat, currency: fiat);
}

/// Parses a non-empty list of exact [PayMethod] names locally to avoid importing `offer/`, and rebuilds the
/// set in [PayMethod] declaration order so iteration order is canonical.
MethodSet? _parseMethods(Object? value) {
  if (value is! List<Object?> || value.isEmpty) return null;
  final found = <PayMethod>{};
  for (final item in value) {
    final method = _parsePayMethod(item);
    if (method == null) return null;
    found.add(method);
  }
  return {
    for (final method in PayMethod.values)
      if (found.contains(method)) method,
  };
}

/// Matches an exact [PayMethod] name.
PayMethod? _parsePayMethod(Object? value) {
  if (value is! String) return null;
  for (final method in PayMethod.values) {
    if (method.name == value) return method;
  }
  return null;
}
