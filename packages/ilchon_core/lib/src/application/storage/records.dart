/// The canonical JSON text of every stored record.
///
/// A record is written field by field in a fixed order with no whitespace, so the same value is the same
/// bytes on every target. A record is read by its shape only: the order of its fields does not matter.
///
/// ```dart
/// final bytes = encodeRecord('of:seq', 1767225600000); // the text 1767225600000
/// final settings = encodeRecord('ui:memo', {'draft': '', 'tab': 'board', 'room': null});
/// // {"tab":"board","room":null,"draft":""}
/// final back = decodeRecord('ui:memo', settings); // {tab: board, room: null, draft: }
/// ```
///
/// Values are `String`, `int`, `double`, `bool`, `null`, `List`, `Map<String, Object?>`, `Uint8List` (written
/// `{"$b":"<base64url>"}`) and `BigInt` (written `{"$i":"<decimal>"}` past 2^53). Use `BigInt` for exact
/// integers past 2^53 across targets. Native `int`s past that limit are also tagged on targets that
/// distinguish them from `double`s. Dart2js treats both as JavaScript numbers.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import '../../domain/shared/web_text.dart';
import '../ports/secure_kv.dart';
import 'stored_key.dart';

const _maxExactNumber = 9007199254740992;
final _maxExactInt = BigInt.from(_maxExactNumber);
const _schemaDigits = 10;
final _unsignedDecimal = RegExp(r'^(0|[1-9][0-9]*)$');
final _signedDecimal = RegExp(r'^-?(0|[1-9][0-9]*)$');

/// The bytes of [value] as the record stored under [key].
///
/// Throws an [ArgumentError] when [key] is not a stored key or [value] does not fit its record: a missing
/// field, a field the record does not have, a value of the wrong type, or `NaN` or an infinite number.
/// `meta:schema` takes a nonnegative whole number of at most ten digits. `of:ex:<pk>` takes `true` and
/// is written as no bytes. `meta:snapshot` must carry the `count` and `sha256` of its `keys` (see
/// [snapshotDigest]).
Uint8List encodeRecord(String key, Object? value) {
  final kind = _kindOf(key);
  switch (kind) {
    case StoredKey.metaSchema:
      if (value is! num ||
          !value.isFinite ||
          value.isNegative ||
          value >= 10000000000 ||
          value != value.truncateToDouble()) {
        _bad(key, 'needs a nonnegative whole format number of at most ten digits');
      }
      return utf8.encode(jsNumberText(value.toDouble()));
    case StoredKey.offerExcluded:
      if (value != true) throw ArgumentError.value(value, key, 'true');
      return Uint8List(0);
    default:
      final out = StringBuffer();
      _write(_shapes[kind]!, value, out, key);
      if (kind == StoredKey.metaSnapshot && !_snapshotHolds(value! as Map)) {
        throw ArgumentError.value(value, key, 'count and sha256 of its keys');
      }
      return webUtf8Encode(out.toString());
  }
}

/// The value of the record [bytes] stored under [key], with bytes and big integers read back as such.
///
/// Throws a [StorageException] of [StorageFailure.damaged] when [bytes] are not that record's shape. Throws an
/// [ArgumentError] when [key] is not a stored key. `meta:schema` is read as an `int`, `of:ex:<pk>` as `true`.
/// A `meta:snapshot` whose `count` or `sha256` does not match its `keys` is damaged.
Object? decodeRecord(String key, Uint8List bytes) {
  final kind = _kindOf(key);
  const damaged = StorageException(StorageFailure.damaged);
  switch (kind) {
    case StoredKey.metaSchema:
      final text = bytes.length > _schemaDigits ? '' : String.fromCharCodes(bytes);
      if (!_unsignedDecimal.hasMatch(text)) throw damaged;
      return int.parse(text);
    case StoredKey.offerExcluded:
      if (bytes.isNotEmpty) throw damaged;
      return true;
    default:
      final Object? value;
      try {
        value = _revive(jsonDecode(_readNumberTokens(utf8.decode(bytes))));
      } on Object {
        throw damaged;
      }
      if (!_fits(_shapes[kind]!, value)) throw damaged;
      if (kind == StoredKey.metaSnapshot && !_snapshotHolds(value! as Map)) throw damaged;
      return value;
  }
}

/// The lowercase hex SHA-256 of the canonical text of the `keys` of a `meta:snapshot`, as UTF-8.
///
/// Throws an [ArgumentError] when [keys] is not a map of key names to `Uint8List`.
String snapshotDigest(Map<String, Uint8List> keys) {
  final out = StringBuffer();
  _write(const _Dict(_bytes), keys, out, 'keys');
  return sha256.convert(utf8.encode(out.toString())).toString();
}

bool _snapshotHolds(Map<Object?, Object?> value) {
  final keys = value['keys']! as Map;
  return value['count'] == keys.length && value['sha256'] == snapshotDigest(keys.cast<String, Uint8List>());
}

StoredKey _kindOf(String key) => StoredKey.of(key) ?? (throw ArgumentError.value(key, 'key', 'not a stored key'));

// ---------------------------------------------------------------------------------------------
// Shapes

sealed class _Shape {
  const _Shape();
}

final class _Text extends _Shape {
  const _Text();
}

final class _Words extends _Shape {
  const _Words();
}

final _twelveWords = RegExp(r'^[a-z]+( [a-z]+){11}$');

final class _Num extends _Shape {
  const _Num();
}

final class _Bool extends _Shape {
  const _Bool();
}

final class _True extends _Shape {
  const _True();
}

final class _Bytes extends _Shape {
  const _Bytes();
}

final class _Nullable extends _Shape {
  const _Nullable(this.inner);
  final _Shape inner;
}

final class _List extends _Shape {
  const _List(this.item, {this.isSet = false});
  final _Shape item;

  /// Written without duplicates in UTF-16 code unit order.
  final bool isSet;
}

/// Keys written in UTF-16 code unit order.
final class _Dict extends _Shape {
  const _Dict(this.value);
  final _Shape value;
}

final class _Obj extends _Shape {
  const _Obj(this.fields);
  final List<_Field> fields;
}

/// An object with common fields before and after the fields selected by its discriminator.
final class _Variant extends _Shape {
  const _Variant(this.select, this.variants, {this.before = const [], this.after = const []});
  final Object? Function(Map<Object?, Object?>) select;
  final Map<Object, List<_Field>> variants;
  final List<_Field> before;
  final List<_Field> after;

  List<_Field>? fieldsOf(Object? value) {
    if (value is! Map<Object?, Object?>) return null;
    final fields = variants[select(value)];
    if (fields == null) return null;
    // A field defined for a different variant cannot occur in this one.
    final names = fields.map((field) => field.name).toSet();
    for (final other in variants.values) {
      if (other.any((field) => !names.contains(field.name) && value.containsKey(field.name))) return null;
    }
    return [...before, ...fields, ...after];
  }
}

final class _Field {
  const _Field(this.name, this.shape, {this.optional = false});
  final String name;
  final _Shape shape;

  /// Left out when there is no value.
  final bool optional;
}

const _text = _Text();
const _num = _Num();
const _bool = _Bool();
const _true = _True();
const _bytes = _Bytes();
const _textOrNull = _Nullable(_text);
const _textSet = _List(_text, isSet: true);

const _offerNotice = _Obj([
  _Field('id', _text),
  _Field('n', _num),
  _Field('side', _text),
  _Field('currency', _text),
  _Field('quoteCurrency', _text, optional: true),
  _Field('amountMinor', _num),
  _Field('feePct', _num),
  _Field('methods', _List(_text)),
  _Field('createdAt', _num),
]);

const _chatCommon = [
  _Field('id', _text),
  _Field('contactId', _text),
  _Field('mine', _bool),
  _Field('at', _num),
  _Field('kind', _text),
];

Object? _contactOfferState(Map<Object?, Object?> value) => value['state'];

Object? _chatKind(Map<Object?, Object?> value) {
  final kind = value['kind'];
  return kind == 'done' ? ('done', value['mine']) : kind;
}

const _doneFields = [
  _Field('amountMinor', _num),
  _Field('currency', _text),
  _Field('quoteCurrency', _text, optional: true),
  _Field('status', _text, optional: true),
  _Field('offerId', _text),
];

final Map<StoredKey, _Shape> _shapes = {
  StoredKey.metaSnapshot: const _Obj([
    _Field('from', _num),
    _Field('count', _num),
    _Field('sha256', _text),
    _Field('keys', _Dict(_bytes)),
  ]),
  StoredKey.idRecord: const _Obj([_Field('words', _Words()), _Field('createdAtS', _num), _Field('pubkey', _text)]),
  StoredKey.metaReplaced: _true,
  StoredKey.relContact: const _Obj([
    _Field('id', _text),
    _Field('pubkey', _text),
    _Field('name', _text),
    _Field('createdAt', _num),
    _Field('via', _text, optional: true),
  ]),
  StoredKey.relTombstone: const _Obj([_Field('at', _num)]),
  StoredKey.channel: const _Obj([
    _Field('room', _text, optional: true),
    _Field('roomSentAtS', _num, optional: true),
    _Field('roomAt', _num, optional: true),
    _Field('moves', _List(_num), optional: true),
    _Field('answered', _List(_num), optional: true),
    _Field('moving', _num, optional: true),
    _Field(
      'answerFrom',
      _Obj([_Field('tries', _num, optional: true), _Field('triedAt', _num, optional: true)]),
      optional: true,
    ),
    _Field('pending', _true, optional: true),
    _Field('tries', _num, optional: true),
    _Field('triedAt', _num, optional: true),
    _Field('pinnedUntil', _num, optional: true),
    _Field('boundBy', _text, optional: true),
    _Field('peerSentAtS', _num, optional: true),
  ]),
  StoredKey.relScan: const _Obj([
    _Field('pk', _text),
    _Field('code', _text),
    _Field('at', _num),
    _Field('inviter', _bool),
    _Field('groupId', _text, optional: true),
    _Field('acceptInvite', _text, optional: true),
    _Field('sentAt', _num, optional: true),
    _Field('replied', _bool, optional: true),
    _Field('resends', _num, optional: true),
    _Field('bypassUsed', _bool, optional: true),
    _Field('kp', _text, optional: true),
    _Field('holder', _bool, optional: true),
    _Field('provedIn', _text, optional: true),
    _Field('acked', _true, optional: true),
    _Field('proofSeenAt', _num, optional: true),
    _Field('fired', _true, optional: true),
    _Field('boundIn', _text, optional: true),
    _Field('shaped', _true, optional: true),
    _Field('lapsed', _true, optional: true),
    _Field('via', _text, optional: true),
  ]),
  StoredKey.relCodes: const _List(
    _Obj([
      _Field('code', _text),
      _Field('createdAt', _num),
      _Field('used', _bool),
      _Field('usedBy', _text, optional: true),
      _Field('holderUses', _Dict(_Obj([_Field('in', _text), _Field('at', _num)])), optional: true),
    ]),
  ),
  StoredKey.relConfirm: const _Obj([
    _Field('groupId', _text),
    _Field('code', _text),
    _Field('at', _num),
    _Field('resends', _num, optional: true),
  ]),
  StoredKey.relJoined: const _List(_text),
  StoredKey.relReads: _textSet,
  StoredKey.relMyReads: _textSet,
  StoredKey.offerMine: const _Obj([
    _Field('id', _text),
    _Field('side', _text),
    _Field('currency', _text),
    _Field('quoteCurrency', _text, optional: true),
    _Field('amountMinor', _num),
    _Field('premium', _num),
    _Field('methods', _List(_text)),
    _Field('createdAt', _num),
    _Field('version', _num),
    _Field('postedAt', _num),
  ]),
  StoredKey.offerSeq: _num,
  StoredKey.offerAudience: const _Obj([
    _Field('state', _text),
    _Field('room', _text, optional: true),
    _Field('handedN', _num, optional: true),
    _Field(
      'last',
      _Obj([
        _Field('kind', _text),
        _Field('n', _num),
        _Field('version', _num, optional: true),
        _Field('key', _text),
        _Field('receipt', _text, optional: true),
        _Field('lost', _bool),
        _Field('published', _bool),
      ]),
      optional: true,
    ),
  ]),
  StoredKey.offerOut: const _Obj([
    _Field('room', _text),
    _Field('lastN', _num),
    _Field('lastId', _text, optional: true),
  ]),
  StoredKey.offerIn: const _Variant(
    _contactOfferState,
    {
      'none': [],
      'shown': [_Field('notice', _offerNotice), _Field('receivedAt', _num)],
      'gone': [_Field('id', _text), _Field('lastNotice', _offerNotice, optional: true)],
    },
    before: [_Field('state', _text)],
    after: [_Field('seenN', _num), _Field('room', _text)],
  ),
  StoredKey.tradeRoom: const _List(
    _Variant(_chatKind, {
      'text': [
        _Field('text', _text),
        _Field('status', _text, optional: true),
        _Field('sendKey', _text, optional: true),
        _Field('basisOfferId', _text, optional: true),
        _Field('amountMinor', _num, optional: true),
        _Field('method', _text, optional: true),
      ],
      'offerRef': [_Field('owner', _text), _Field('offerId', _text)],
      ('done', true): [..._doneFields, _Field('sendKey', _text, optional: true)],
      ('done', false): [..._doneFields, _Field('basisOfferId', _textOrNull, optional: true)],
      'changed': [_Field('offerId', _text)],
      'scamCheck': [_Field('gate', _text), _Field('answer', _text), _Field('cardId', _text, optional: true)],
      'peerNewer': [],
    }, before: _chatCommon),
  ),
  StoredKey.tradeStep: const _Obj([_Field('key', _text), _Field('step', _text), _Field('card', _text)]),
  StoredKey.inboxSeen: const _List(_text),
  StoredKey.outboxPending: _textSet,
  StoredKey.recoveryListAt: _num,
  StoredKey.recoveryListSync: const _Obj([_Field('merged', _Dict(_true)), _Field('pending', _List(_text))]),
  StoredKey.recoveryListNewer: _true,
  StoredKey.settings: const _Obj([
    _Field('lang', _text, optional: true),
    _Field('sort', _text),
    _Field('relockMin', _num),
    _Field('relays', _Nullable(_List(_text))),
    _Field('relayAuto', _bool, optional: true),
    _Field('lnAddress', _textOrNull),
    _Field('currency', _text, optional: true),
    _Field('push', _bool),
  ]),
  StoredKey.uiMemo: const _Obj([_Field('tab', _text), _Field('room', _textOrNull), _Field('draft', _text)]),
};

// ---------------------------------------------------------------------------------------------
// Writing

Never _bad(String at, String why) => throw ArgumentError('$at: $why');

void _write(_Shape shape, Object? value, StringBuffer out, String at) {
  if (shape is _Nullable) {
    if (value == null) {
      out.write('null');
    } else {
      _write(shape.inner, value, out, at);
    }
    return;
  }
  switch (shape) {
    case _Text():
      if (value is! String) _bad(at, 'needs a String, got ${value.runtimeType}');
      out.write(jsJsonString(value));
    case _Words():
      if (value is! String || !_twelveWords.hasMatch(value)) _bad(at, 'needs twelve normalized words');
      out.write(jsJsonString(value));
    case _Num():
      _writeNumber(value, out, at);
    case _Bool():
      if (value is! bool) _bad(at, 'needs a bool, got ${value.runtimeType}');
      out.write(value);
    case _True():
      if (value is! bool || !value) _bad(at, 'needs true');
      out.write('true');
    case _Bytes():
      if (value is! Uint8List) _bad(at, 'needs bytes, got ${value.runtimeType}');
      out.write('{"\$b":"${_byteText(value)}"}');
    case _List():
      if (value is! List || value is Uint8List) _bad(at, 'needs an array, got ${value.runtimeType}');
      var items = value;
      if (shape.isSet) {
        if (items.any((e) => e is! String)) _bad(at, 'a set holds Strings');
        items = ({...items.cast<String>()}.toList()..sort());
      }
      out.write('[');
      for (var i = 0; i < items.length; i++) {
        if (i > 0) out.write(',');
        _write(shape.item, items[i], out, '$at[$i]');
      }
      out.write(']');
    case _Dict():
      if (value is! Map) _bad(at, 'needs a Map, got ${value.runtimeType}');
      if (value.keys.any((k) => k is! String)) _bad(at, 'keys are Strings');
      final names = value.keys.cast<String>().toList()..sort();
      out.write('{');
      for (var i = 0; i < names.length; i++) {
        if (i > 0) out.write(',');
        out.write('${jsJsonString(names[i])}:');
        _write(shape.value, value[names[i]], out, '$at.${names[i]}');
      }
      out.write('}');
    case _Obj():
      _writeFields(shape.fields, value, out, at);
    case _Variant():
      final fields = shape.fieldsOf(value);
      if (fields == null) _bad(at, 'needs fields for a valid record variant');
      _writeFields(fields, value, out, at);
    case _Nullable():
      _bad(at, 'unreachable');
  }
}

String _byteText(Uint8List bytes) => base64Url.encode(bytes).replaceAll('=', '');

void _writeFields(List<_Field> fields, Object? value, StringBuffer out, String at) {
  if (value is! Map<String, Object?>) _bad(at, 'needs a Map<String, Object?>, got ${value.runtimeType}');
  final known = {for (final f in fields) f.name};
  for (final name in value.keys) {
    if (!known.contains(name)) _bad(at, 'has no field $name');
  }
  out.write('{');
  var first = true;
  for (final f in fields) {
    final present = value.containsKey(f.name);
    final v = value[f.name];
    final nullable = f.shape is _Nullable;
    if (f.optional && (!present || (v == null && !nullable))) continue;
    if (!present) _bad(at, 'lacks field ${f.name}');
    if (!first) out.write(',');
    first = false;
    out.write('${jsJsonString(f.name)}:');
    _write(f.shape, v, out, '$at.${f.name}');
  }
  out.write('}');
}

void _writeNumber(Object? value, StringBuffer out, String at) {
  if (value is BigInt) {
    if (value.abs() > _maxExactInt) {
      out.write('{"\$i":"$value"}');
    } else {
      out.write(value);
    }
    return;
  }
  if (value is! num || !value.isFinite) _bad(at, 'needs a finite number');
  final number = value.toDouble();
  // On dart2js even Infinity and whole doubles can pass an int type test.
  if (value is int && !identical(value, number) && (value < -_maxExactNumber || value > _maxExactNumber)) {
    out.write('{"\$i":"$value"}');
  } else {
    out.write(jsNumberText(number));
  }
}

// ---------------------------------------------------------------------------------------------
// Reading

final _jsonTokens = RegExp(r'"(?:[^"\\]|\\[\s\S])*"|(-?(?:0|[1-9][0-9]*)(?:\.[0-9]+)?(?:[eE][+-]?[0-9]+)?)');

/// Checks wide integer spellings before JSON decoding can round them on dart2js or preserve them as
/// native ints. Accept the spelling that [jsNumberText] can write for a finite double and read it as
/// a double. Exact integers beyond the limit use the decimal tag.
String _readNumberTokens(String text) => text.replaceAllMapped(_jsonTokens, (match) {
  final token = match[1];
  if (token == null || token.length < 16 || !_signedDecimal.hasMatch(token)) return match[0]!;
  final number = double.parse(token);
  if (number.abs() < _maxExactNumber) return token;
  if (!number.isFinite || jsNumberText(number) != token) {
    throw const FormatException('large integers need a decimal tag');
  }
  return number.abs() == _maxExactNumber ? token : '$token.0';
});

Object? _revive(Object? json) {
  switch (json) {
    case List():
      return [for (final e in json) _revive(e)];
    case Map():
      if (json.length == 1) {
        final b = json['\$b'];
        if (b is String) {
          final bytes = base64Url.decode(base64Url.normalize(b));
          if (_byteText(bytes) != b) throw const FormatException('expected unpadded base64url');
          return bytes;
        }
        final i = json['\$i'];
        if (i is String) {
          if (!_signedDecimal.hasMatch(i)) throw const FormatException('expected decimal integer');
          return BigInt.parse(i, radix: 10);
        }
      }
      return {for (final e in json.entries) e.key as String: _revive(e.value)};
    case num() when !json.isFinite:
      throw const FormatException('expected a finite number');
    default:
      return json;
  }
}

bool _fits(_Shape shape, Object? v) {
  switch (shape) {
    case _Nullable():
      return v == null || _fits(shape.inner, v);
    case _Text():
      return v is String;
    case _Words():
      return v is String && _twelveWords.hasMatch(v);
    case _Num():
      return v is num || v is BigInt;
    case _Bool():
      return v is bool;
    case _True():
      return v is bool && v;
    case _Bytes():
      return v is Uint8List;
    case _List():
      return v is List && v is! Uint8List && v.every((e) => _fits(shape.item, e));
    case _Dict():
      return v is Map && v.values.every((e) => _fits(shape.value, e));
    case _Obj():
      return _fitsFields(shape.fields, v);
    case _Variant():
      final fields = shape.fieldsOf(v);
      return fields != null && _fitsFields(fields, v);
  }
}

bool _fitsFields(List<_Field> fields, Object? v) {
  if (v is! Map) return false;
  for (final f in fields) {
    if (!v.containsKey(f.name)) {
      if (f.optional) continue;
      return false;
    }
    if (!_fits(f.shape, v[f.name])) return false;
  }
  return true;
}
