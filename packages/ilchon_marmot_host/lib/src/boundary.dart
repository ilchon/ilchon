import 'dart:convert';
import 'dart:typed_data';

/// A validated lowercase 32-byte identifier.
extension type Hex32._(String value) {
  factory Hex32(String value) {
    _hex(value, 64);
    return Hex32._(value);
  }
}

/// An MLS group identifier, carried unchanged across the facade boundary.
extension type RoomId._(String value) {
  factory RoomId(String value) {
    _hex(value, null);
    return RoomId._(value);
  }
}

/// The boundary room id under a name that can coexist with the core port type.
typedef FacadeRoomId = RoomId;

/// A validated variable-length message identifier.
extension type MessageId._(String value) {
  factory MessageId(String value) {
    _hex(value, null);
    return MessageId._(value);
  }
}

/// A signed-event signature.
extension type Hex64._(String value) {
  factory Hex64(String value) {
    _hex(value, 128);
    return Hex64._(value);
  }
}

/// A public WebSocket endpoint, without credentials or fragments.
extension type RelayUrl._(String value) {
  factory RelayUrl(String value) {
    final uri = Uri.tryParse(value);
    if (uri == null ||
        !{'ws', 'wss'}.contains(uri.scheme) ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasFragment) {
      throw const FormatException('invalid_relay');
    }
    return RelayUrl._(value);
  }
}

void _hex(String value, int? length) {
  if (!RegExp(r'^[0-9a-f]+$').hasMatch(value) || (length != null && value.length != length)) {
    throw const FormatException('invalid_hex');
  }
}

typedef JsonMap = Map<String, Object?>;

Object? _freeze(Object? value) => switch (value) {
  Map<String, Object?> m => Map<String, Object?>.unmodifiable(m.map((k, v) => MapEntry(k, _freeze(v)))),
  Uint8List b => Uint8List.fromList(b).asUnmodifiableView(),
  List<Object?> l => List<Object?>.unmodifiable(l.map(_freeze)),
  _ => value,
};

/// An immutable JSON value validated against a facade function's schema.
class BoundaryValue {
  BoundaryValue(Object? value) : _value = _freeze(value);
  BoundaryValue._frozen(this._value);
  final Object? _value;
  Object? toJson() => _value;
}

/// A validated input for one named facade function.
final class FacadeInput extends BoundaryValue {
  FacadeInput._(this.method, JsonMap value) : super(value);
  final String method;
  JsonMap get fields => toJson()! as JsonMap;
}

/// A successful or failed facade envelope. Unknown optional fields survive round trips.
final class FacadeOutput extends BoundaryValue {
  FacadeOutput._(JsonMap super.value);
  FacadeOutput._export(JsonMap envelope, Uint8List bytes)
    : super._frozen(
        Map<String, Object?>.unmodifiable(
          envelope.map((key, value) => MapEntry(key, key == 'value' ? bytes.asUnmodifiableView() : _freeze(value))),
        ),
      );
  JsonMap get fields => toJson()! as JsonMap;
  bool get ok => fields['ok']! as bool;
  Object? get value => fields['value'];
  String? get code => fields['code'] as String?;
  bool get retry => fields['retry'] as bool? ?? false;
  String? get detail => fields['detail'] as String?;
}

/// A NIP-01 event. Parsing checks shape; cryptographic verification remains in the facade.
final class NostrEvent extends BoundaryValue {
  NostrEvent.fromJson(JsonMap value) : super(value) {
    _event(value);
  }
  JsonMap get fields => toJson()! as JsonMap;
  String get id => fields['id']! as String;
  String get pubkey => fields['pubkey']! as String;
  int get kind => fields['kind']! as int;
  int get createdAt => fields['created_at']! as int;
  List<List<String>> get tags => (fields['tags']! as List).map((v) => (v as List).cast<String>()).toList();
  String get content => fields['content']! as String;
}

/// The persisted facade state envelope before compression.
final class StateBlob extends BoundaryValue {
  StateBlob.fromBytes(Uint8List bytes) : super(bytes) {
    if (bytes.length < 26 || ascii.decode(Uint8List.sublistView(bytes, 0, 4), allowInvalid: true) != 'IMDK') {
      throw const FormatException('invalid_state_header');
    }
  }
  Uint8List get bytes => toJson()! as Uint8List;
  int get format => bytes[4] * 256 + bytes[5];
}

/// A checked view of a durable publication obligation.
final class ObligationView extends BoundaryValue {
  ObligationView.fromJson(JsonMap value) : super(value) {
    _obligation(value);
  }
  JsonMap get fields => toJson()! as JsonMap;
  String get id => fields['id']! as String;
  String get kind => fields['kind']! as String;
  String? get roomId => fields['room_id'] as String?;
  NostrEvent get event => NostrEvent.fromJson(fields['event']! as JsonMap);
  List<JsonMap> get targets => (fields['targets']! as List).cast<JsonMap>();
}

/// A stable application effect; ids are supplied by the facade.
final class FacadeEffect extends BoundaryValue {
  FacadeEffect.fromJson(JsonMap value) : super(value) {
    _effect(value);
  }
  JsonMap get fields => toJson()! as JsonMap;
  String get id => fields['id']! as String;
  String get type => fields['type']! as String;
}

/// A request that can be fulfilled without giving account secrets to the facade.
final class SignRequest extends BoundaryValue {
  SignRequest.fromJson(JsonMap value) : super(value) {
    _sign(value);
  }
  JsonMap get fields => toJson()! as JsonMap;
}

typedef _Check = void Function(Object?);
void _string(Object? v) {
  if (v is! String) throw const FormatException('expected_string');
}

void _int(Object? v) {
  if (v is! int) throw const FormatException('expected_integer');
}

void _nat(Object? v) {
  _int(v);
  if ((v! as int) < 0) throw const FormatException('negative_integer');
}

void _bool(Object? v) {
  if (v is! bool) throw const FormatException('expected_boolean');
}

void _h32(Object? v) {
  _string(v);
  Hex32(v! as String);
}

void _h64(Object? v) {
  _string(v);
  Hex64(v! as String);
}

void _room(Object? v) {
  _string(v);
  RoomId(v! as String);
}

void _relay(Object? v) {
  _string(v);
  RelayUrl(v! as String);
}

void _null(Object? v) {
  if (v != null) throw const FormatException('expected_null');
}

_Check _nullable(_Check f) => (v) {
  if (v != null) f(v);
};
_Check _list(_Check f) => (v) {
  if (v is! List) throw const FormatException('expected_array');
  for (final x in v) {
    f(x);
  }
};
_Check _enum(Set<String> choices) => (v) {
  if (!choices.contains(v)) throw const FormatException('invalid_enum');
};
void _object(Object? v) {
  if (v is! JsonMap) throw const FormatException('expected_object');
}

_Check _shape(Map<String, _Check> fields, [Map<String, _Check> optional = const {}]) => (v) {
  _object(v);
  final m = v! as JsonMap;
  for (final e in fields.entries) {
    if (!m.containsKey(e.key)) throw FormatException('missing_${e.key}');
    e.value(m[e.key]);
  }
  for (final e in optional.entries) {
    if (m.containsKey(e.key)) e.value(m[e.key]);
  }
};
void _bytes(Object? v) {
  if (v is Uint8List) return;
  if (v is! List) throw const FormatException('expected_array');
  for (final b in v) {
    if (b is! int || b < 0 || b > 255) throw const FormatException('invalid_byte');
  }
}

final _tags = _list(_list(_string));
final _unsigned = _shape({
  'id': _h32,
  'pubkey': _h32,
  'created_at': _int,
  'kind': _nat,
  'tags': _tags,
  'content': _string,
});
void _event(Object? v) {
  _unsigned(v);
  _shape({'sig': _h64})(v);
}

final _statuses = {
  'not_attempted',
  'attempting',
  'accepted',
  'failed',
  'possibly_exposed',
  'retryable_unavailable',
  'attempted_failed',
  'policy_prohibited',
};
final _kinds = {'commit', 'app', 'proposal', 'welcome', 'key_package', 'relay_list', 'deletion'};
final _lifecycle = {
  'stable',
  'pending_publish',
  'converging',
  'blocked',
  'parked',
  'unrecoverable',
  'quarantined',
  'removed',
  'disbanded',
};
final _roomView = _shape({
  'room_id': _room,
  'nostr_group_id': _h32,
  'epoch': _nat,
  'members': _list(_h32),
  'admins': _list(_h32),
  'lifecycle': _enum(_lifecycle),
  'queued_intents': _bool,
  'name': _string,
  'description': _string,
  'relays': _list(_relay),
});
void _obligation(Object? v) {
  _shape({
    'id': _h32,
    'kind': _enum(_kinds),
    'room_id': _nullable(_room),
    'event': _event,
    'ack_goal': _enumIntOne,
    'mls': _enum({'pending', 'confirmed', 'rolled_back', 'not_applicable'}),
    'app_event_id': _nullable(_h32),
    'created_ms': _int,
    'targets': _list(
      _shape({'relay': _relay, 'status': _enum(_statuses), 'attempts': _nat, 'due_in_ms': _nullable(_nat)}),
    ),
    'complete': _bool,
    'possible_exposure': _bool,
  })(v);
  final m = v! as JsonMap;
  final fan = {'welcome', 'key_package', 'relay_list', 'deletion'}.contains(m['kind']);
  if (!fan &&
      (m['targets']! as List).any(
        (t) => {'attempted_failed', 'policy_prohibited'}.contains((t as JsonMap)['status']),
      )) {
    throw const FormatException('invalid_target_kind');
  }
}

void _enumIntOne(Object? v) {
  if (v != 1) throw const FormatException('invalid_ack_goal');
}

void _sign(Object? v) {
  _shape({
    'request_id': _h32,
    'purpose': _enum({'event', 'welcome_wrap'}),
    'unsigned': _unsigned,
    'recipient': _nullable(_h32),
  })(v);
  final m = v! as JsonMap;
  if (m['purpose'] == 'welcome_wrap' && (m['recipient'] == null || (m['unsigned']! as JsonMap)['kind'] != 444)) {
    throw const FormatException('invalid_wrap_request');
  }
}

void _effect(Object? v) {
  _shape({'id': _string, 'type': _string})(v);
  final m = v! as JsonMap;
  final base = <String, _Check>{'room_id': _room};
  switch (m['type']) {
    case 'delivered':
      _shape({
        ...base,
        'sender': _h32,
        'app_event_id': _h32,
        'message_id': _room,
        'kind': _nat,
        'content': _string,
        'tags': _tags,
        'created_at': _int,
        'epoch': _nat,
      })(m);
      if (m['id'] != 'delivered:${m['message_id']}') throw const FormatException('invalid_effect_id');
    case 'withdrawn':
      _shape({
        ...base,
        'app_event_id': _h32,
        'message_id': _room,
        'own': _bool,
        'reason': _enum({'losing_branch', 'beyond_anchor', 'beyond_retention', 'undecryptable'}),
      })(m);
      if (m['id'] != 'withdrawn:${m['message_id']}') throw const FormatException('invalid_effect_id');
    case 'room_changed':
      _shape({...base, 'epoch': _nat, 'members': _list(_h32)})(m);
    case 'pending_resolved':
      _shape({
        ...base,
        'obligation_id': _h32,
        'result': _enum({'confirmed', 'rolled_back', 'superseded'}),
        'intent': _nullable(
          _enum({'reissued', 'conflict', 'already_satisfied', 'reinvite_required', 'abandoned', 'not_member'}),
        ),
      })(m);
    case 'own_published' || 'own_failed':
      _shape({...base, 'app_event_id': _h32})(m);
    case 'room_removed':
      _shape({
        ...base,
        'reason': _enum({'removed', 'disbanded'}),
      })(m);
    case 'other':
      _shape({'code': _string})(m);
    case 'resendNeeded':
      _shape({'receipt': _string})(m);
    default:
      throw const FormatException('invalid_effect_type');
  }
  final expected = switch (m['type']) {
    'room_changed' => 'room_changed:${m['room_id']}:${m['epoch']}',
    'pending_resolved' => 'pending_resolved:${m['obligation_id']}',
    'own_published' => 'own_published:${m['app_event_id']}',
    'own_failed' => 'own_failed:${m['app_event_id']}',
    'room_removed' => 'room_removed:${m['room_id']}',
    _ => null,
  };
  if (expected != null && m['id'] != expected) throw const FormatException('invalid_effect_id');
}

void _outcome(Object? v) {
  _shape({
    'result': _enum({'accepted', 'accepted_duplicate', 'accepted_readback', 'rejected', 'not_sent', 'unknown'}),
  })(v);
  if ((v! as JsonMap)['result'] == 'rejected') {
    _shape({
      'prefix': _enum({
        'blocked',
        'invalid',
        'pow',
        'restricted',
        'unsupported',
        'mute',
        'rate_limited',
        'auth_required',
        'error',
        'none',
      }),
    })(v);
  }
}

final _welcome = _shape({'wrap_id': _h32, 'rumor': _unsigned, 'seal_pubkey': _h32});
void _welcomeComponents(Object? value) {
  if (value is List) {
    _list(_nat)(value);
  } else {
    _shape({'ids': _list(_nat)})(value);
  }
}

void _inboxes(Object? v) {
  _object(v);
  for (final e in (v! as JsonMap).entries) {
    _h32(e.key);
    _list(_relay)(e.value);
  }
}

final _bundle = <String, _Check>{'obligations': _list(_obligation), 'effects': _list(_effect)};
final _signedBundle = {..._bundle, 'sign_requests': _list(_sign)};
final _mutation = <String, _Check>{'dirty': _bool, 'revision': _nat};
final _openView = _shape(
  {
    'rooms': _list(_roomView),
    'obligations': _list(_obligation),
    'sign_requests': _list(_sign),
    'quarantined': _list(_room),
    'hydration_rollbacks': _list(_room),
    ..._mutation,
  },
  {
    'status': _enum({'ready', 'needs_signature'}),
    'effects': _list(_effect),
  },
);
final _signCompleteBundle = _shape({..._signedBundle, ..._mutation});
void _signCompleteView(Object? value) {
  _object(value);
  final m = value! as JsonMap;
  if (m.containsKey('status') || m.containsKey('rooms')) {
    _openView(m);
  } else {
    _signCompleteBundle(m);
  }
}

String _ingestLabel(String value) =>
    value.replaceAllMapped(RegExp(r'([a-z])([A-Z])'), (m) => '${m[1]}_${m[2]}').toLowerCase();

void _normalizeIngest(JsonMap value) {
  // The release facade serializes MDK enum variant names as PascalCase.
  if (value['disposition'] case final String disposition) {
    final separator = disposition.indexOf(':');
    if (separator >= 0) {
      final normalized = disposition.substring(0, separator + 1) + _ingestLabel(disposition.substring(separator + 1));
      value['disposition'] = switch (normalized) {
        'ignored:duplicate' || 'ignored:own_echo' => 'duplicate',
        _ => normalized,
      };
    }
  }
  if (value['lineage'] case final String lineage) value['lineage'] = _ingestLabel(lineage);
}

final _inputs = <String, _Check>{
  for (final n in ['info', 'export_state', 'state_revision', 'close', 'key_packages', 'rooms', 'obligations'])
    n: _object,
  'open': _shape({'state': _nullable(_bytes), 'now_ms': _int, 'identity_pubkey': _h32}),
  'relay_lists_prepare': _shape({
    'write_relays': _list(_relay),
    'inbox_relays': _list(_relay),
    'targets': _list(_relay),
    'created_at': _int,
  }),
  'key_package_publish': _shape({'slot_d': _h32, 'targets': _list(_relay), 'created_at': _int}),
  'key_package_retire': _shape({'event_id': _h32, 'now_ms': _int}),
  for (final n in ['key_package_sweep', 'wake_plan', 'connectivity_restored']) n: _shape({'now_ms': _int}),
  'key_package_check': _shape({'event': _event, 'expected_pubkey': _h32}),
  'room_create': _shape({
    'members_kp_events': _list(_event),
    'name': _string,
    'description': _string,
    'relays': _list(_relay),
    'inbox_targets': _inboxes,
    'created_at': _int,
  }),
  'room_invite': _shape({'room_id': _room, 'kp_events': _list(_event), 'inbox_targets': _inboxes}),
  for (final n in ['room_self_update', 'room_forget', 'room', 'commit_refusals_ack', 'conformance_snapshot'])
    n: _shape({'room_id': _room}),
  for (final n in ['room_retry_parked', 'advance']) n: _shape({'room_id': _room, 'now_ms': _int}),
  'app_send': _shape({'room_id': _room, 'kind': _nat, 'content': _string, 'tags': _tags, 'created_at': _int}),
  for (final n in ['welcome_preview', 'welcome_join']) n: _welcome,
  'ingest': _shape({'event': _event}),
  'attempts_begin': _shape(
    {'obligation_id': _h32, 'target_indexes': _list(_nat), 'now_ms': _int},
    {
      'limits': _list(_shape({'index': _nat, 'max_event_bytes': _nullable(_nat), 'reachable': _bool})),
    },
  ),
  'attempt_report': _shape({'obligation_id': _h32, 'target_index': _nat, 'outcome': _outcome, 'now_ms': _int}),
  'retained_commits': _shape({}, {'now_ms': _int}),
  'republish_same_bytes': _shape({'event_id': _h32, 'now_ms': _int}, {'targets': _list(_relay)}),
  'peer_progress_seen': _shape({'room_id': _room, 'epoch': _nat}),
  'set_clock_ms': _shape({'ms': _int}),
  'app_published_ack': _shape({'event_ids': _list(_h32)}),
  'sign_complete': _shape({
    'results': _list((v) {
      _shape({'request_id': _h32})(v);
      final m = v! as JsonMap;
      if (m.containsKey('sig') == m.containsKey('wrap')) throw const FormatException('invalid_sign_result');
      if (m.containsKey('sig')) {
        _h64(m['sig']);
      } else {
        _event(m['wrap']);
      }
    }),
  }),
  'recall': _shape({'room_id': _room, 'keys': _list(_h32)}),
};
final _outputs = <String, _Check>{
  'info': _shape({
    'facade_api': _string,
    'facade_build': _string,
    'mdk_tag': _string,
    'mdk_commit': _string,
    'openmls_commit': _string,
    'state_format': _nat,
    'features': _list(_string),
  }),
  'open': _openView,
  'export_state': _bytes,
  'state_revision': _nat,
  for (final n in [
    'close',
    'key_package_retire',
    'room_forget',
    'set_clock_ms',
    'app_published_ack',
    'commit_refusals_ack',
    'peer_progress_seen',
  ])
    n: _null,
  'relay_lists_prepare': _shape({'sign_requests': _list(_sign), ..._mutation}),
  'key_package_publish': _shape({
    'sign_requests': _list(_sign),
    'key_package_ref': _h32,
    'created_at': _int,
    ..._mutation,
  }),
  'key_package_sweep': _shape({'deleted': _nat, ..._mutation}),
  'key_package_check': _shape({
    'ok': _bool,
    'reasons': _list(_string),
    'key_package_ref': _nullable(_h32),
    'not_after': _nullable(_int),
    'last_resort': _nullable(_bool),
    'components': _list(_nat),
  }),
  'key_packages': _list(
    _shape({
      'event_id': _h32,
      'ref': _h32,
      'slot_d': _h32,
      'not_after': _int,
      'state': _enum({'pending', 'current', 'retired'}),
    }),
  ),
  'room_create': _shape({'room_id': _room, 'sign_requests': _list(_sign), 'effects': _list(_effect), ..._mutation}),
  for (final n in ['room_invite', 'room_self_update']) n: _signCompleteBundle,
  'sign_complete': _signCompleteView,
  for (final n in ['room_retry_parked', 'attempt_report', 'advance']) n: _shape({..._bundle, ..._mutation}),
  'rooms': _list(_roomView),
  'room': _roomView,
  'app_send': _shape({'app_event_id': _h32, 'queued': _bool, ..._signedBundle, ..._mutation}),
  'welcome_preview': _shape({
    'room_id': _room,
    'epoch': _nat,
    'inviter': _h32,
    'name': _string,
    'description': _string,
    'admins': _list(_h32),
    'relays': _list(_relay),
    'members': _list(_h32),
    'components': _welcomeComponents,
    'key_package_event': _nullable(_h32),
  }),
  'welcome_join': _shape({'room_id': _room, ..._bundle, ..._mutation}),
  'ingest': _shape({
    'disposition': (v) {
      _string(v);
      if (!RegExp(
        r'^(processed|buffered|deferred|duplicate|ignored:[a-z_]+|stale:[a-z_]+|rejected:[a-z_]+|local:[a-z_]+|resource_refused:[a-z_]+|unsupported:group_recovery)$',
      ).hasMatch(v! as String)) {
        throw const FormatException('invalid_disposition');
      }
    },
    'lineage': _nullable(_enum({'uncontested', 'contested_fork'})),
    ..._bundle,
    ..._mutation,
  }),
  'obligations': _list(_obligation),
  'retained_commits': _list(
    _shape({'event_id': _h32, 'room_id': _room, 'acknowledged_relay': _relay, 'check_at_ms': _nat}),
  ),
  'republish_same_bytes': _shape({'staged': _bool}, {'obligations': _list(_obligation), ..._mutation}),
  'attempts_begin': _shape({
    'persist_required': _bool,
    'targets': _list(_shape({'index': _nat, 'status': _enum(_statuses), 'refused': _bool, 'held': _bool})),
    ..._mutation,
  }),
  'wake_plan': _list(
    _shape({
      'room_id': _nullable(_room),
      'due_in_ms': _nat,
      'why': _enum({'convergence', 'retry', 'queued', 'lifecycle'}),
    }),
  ),
  'conformance_snapshot': _object,
  'connectivity_restored': _shape({'woken': _nat, ..._mutation}),
  'recall': _shape({'dropped': _list(_h32), ..._mutation}),
};
const _errors = {
  'bad_input',
  'unknown_room',
  'room_busy',
  'transient',
  'duplicate',
  'kp_incompatible',
  'kp_expired',
  'kp_gone',
  'clock_skew',
  'not_supported',
  'not_ready',
  'state_format',
  'state_corrupt',
  'version_mismatch',
  'closed',
  'internal',
};

/// JSON is the sole facade call surface, shared by wasm and test engines.
abstract interface class FacadeEngine {
  Future<String> call(String method, String inputJson);
}

/// Creates a fresh facade instance after shutdown or an uncommitted failure.
abstract interface class FacadeFactory {
  Future<FacadeEngine> create();
}

/// Function-specific parsing with forward-compatible optional fields.
abstract final class FacadeBoundary {
  static Set<String> get methods => Set.unmodifiable(_inputs.keys);
  static void validateInput(String method, JsonMap input) {
    final check = _inputs[method];
    if (check == null) throw const FormatException('unknown_function');
    check(input);
  }

  static FacadeInput parseInput(String method, String json) {
    final check = _inputs[method];
    if (check == null) throw const FormatException('unknown_function');
    final value = jsonDecode(json);
    check(value);
    return FacadeInput._(method, value as JsonMap);
  }

  static FacadeOutput parseOutput(String method, String json) {
    final check = _outputs[method];
    if (check == null) throw const FormatException('unknown_function');
    final value = jsonDecode(json);
    _shape({'ok': _bool})(value);
    final m = value as JsonMap;
    if (m['ok'] == true) {
      if (!m.containsKey('value')) throw const FormatException('missing_value');
      if (method == 'ingest' && m['value'] is JsonMap) _normalizeIngest(m['value']! as JsonMap);
      check(m['value']);
      if (method == 'export_state') {
        return FacadeOutput._export(m, Uint8List.fromList((m['value']! as List).cast<int>()));
      }
    } else {
      _shape({'code': _enum(_errors), 'retry': _bool, 'detail': _string})(m);
      if (m['retry'] != {'room_busy', 'transient'}.contains(m['code']) ||
          !RegExp(r'^[a-z][a-z0-9_]{0,63}$').hasMatch(m['detail']! as String) ||
          RegExp(r'[a-f0-9]{32}').hasMatch(m['detail']! as String)) {
        throw const FormatException('invalid_error_envelope');
      }
    }
    return FacadeOutput._(m);
  }
}

/// A key-package event in the relay slot profile.
final class KeyPackageEvent extends BoundaryValue {
  KeyPackageEvent.fromJson(JsonMap value) : super(value) {
    final e = NostrEvent.fromJson(value);
    final slots = e.tags.where((t) => t.isNotEmpty && t.first == 'd').toList();
    if (e.kind != 30443 || slots.length != 1 || slots.single.length != 2) {
      throw const FormatException('invalid_key_package');
    }
    Hex32(slots.single[1]);
  }
  JsonMap get fields => toJson()! as JsonMap;
}

/// A validated room view; the group id and room id are deliberately different types.
final class FacadeRoomView extends BoundaryValue {
  FacadeRoomView.fromJson(JsonMap value) : super(value) {
    _roomView(value);
  }
  JsonMap get fields => toJson()! as JsonMap;
  RoomId get roomId => RoomId(fields['room_id']! as String);
  Hex32 get nostrGroupId => Hex32(fields['nostr_group_id']! as String);
  int get epoch => fields['epoch']! as int;
  List<Hex32> get members => (fields['members']! as List).cast<String>().map(Hex32.new).toList();
}

/// A relay result with no free-form message retained.
final class TargetOutcome extends BoundaryValue {
  TargetOutcome.fromJson(JsonMap value) : super(value) {
    _outcome(value);
  }
  factory TargetOutcome.accepted() => TargetOutcome.fromJson({'result': 'accepted'});
  factory TargetOutcome.duplicate() => TargetOutcome.fromJson({'result': 'accepted_duplicate'});
  factory TargetOutcome.readback() => TargetOutcome.fromJson({'result': 'accepted_readback'});
  factory TargetOutcome.notSent() => TargetOutcome.fromJson({'result': 'not_sent'});
  factory TargetOutcome.unknown() => TargetOutcome.fromJson({'result': 'unknown'});
  factory TargetOutcome.rejected(String prefix) => TargetOutcome.fromJson({'result': 'rejected', 'prefix': prefix});
}

typedef AttemptLimit = ({int index, int? maxEventBytes, bool reachable});

/// Typed construction of all production request shapes. Serialization and parsing
/// share the same validators, including nested events and signatures.
abstract final class FacadeRequests {
  static FacadeInput _make(String method, JsonMap value) => FacadeBoundary.parseInput(method, jsonEncode(value));
  static FacadeInput info() => _make('info', {});
  static FacadeInput open({required StateBlob? state, required int nowMs, required Hex32 identityPubkey}) =>
      _make('open', {'state': state?.toJson(), 'now_ms': nowMs, 'identity_pubkey': identityPubkey.value});
  static FacadeInput exportState() => _make('export_state', {});
  static FacadeInput stateRevision() => _make('state_revision', {});
  static FacadeInput close() => _make('close', {});
  static FacadeInput relayListsPrepare({
    required List<RelayUrl> writeRelays,
    required List<RelayUrl> inboxRelays,
    required List<RelayUrl> targets,
    required int createdAt,
  }) => _make('relay_lists_prepare', {
    'write_relays': writeRelays,
    'inbox_relays': inboxRelays,
    'targets': targets,
    'created_at': createdAt,
  });
  static FacadeInput keyPackagePublish({
    required Hex32 slot,
    required List<RelayUrl> targets,
    required int createdAt,
  }) => _make('key_package_publish', {'slot_d': slot.value, 'targets': targets, 'created_at': createdAt});
  static FacadeInput keyPackageRetire(Hex32 eventId, int nowMs) =>
      _make('key_package_retire', {'event_id': eventId.value, 'now_ms': nowMs});
  static FacadeInput keyPackageSweep(int nowMs) => _make('key_package_sweep', {'now_ms': nowMs});
  static FacadeInput keyPackageCheck(NostrEvent event, Hex32 expectedPubkey) =>
      _make('key_package_check', {'event': event.toJson(), 'expected_pubkey': expectedPubkey.value});
  static FacadeInput keyPackages() => _make('key_packages', {});
  static FacadeInput roomCreate({
    required List<NostrEvent> members,
    required String name,
    required String description,
    required List<RelayUrl> relays,
    required Map<Hex32, List<RelayUrl>> inboxTargets,
    required int createdAt,
  }) => _make('room_create', {
    'members_kp_events': members.map((e) => e.toJson()).toList(),
    'name': name,
    'description': description,
    'relays': relays,
    'inbox_targets': inboxTargets,
    'created_at': createdAt,
  });
  static FacadeInput roomInvite(RoomId room, List<NostrEvent> packages, Map<Hex32, List<RelayUrl>> inboxTargets) =>
      _make('room_invite', {
        'room_id': room.value,
        'kp_events': packages.map((e) => e.toJson()).toList(),
        'inbox_targets': inboxTargets,
      });
  static FacadeInput roomSelfUpdate(RoomId room) => _make('room_self_update', {'room_id': room.value});
  static FacadeInput roomForget(RoomId room) => _make('room_forget', {'room_id': room.value});
  static FacadeInput roomRetryParked(RoomId room, int nowMs) =>
      _make('room_retry_parked', {'room_id': room.value, 'now_ms': nowMs});
  static FacadeInput rooms() => _make('rooms', {});
  static FacadeInput room(RoomId room) => _make('room', {'room_id': room.value});
  static FacadeInput appSend({
    required RoomId roomId,
    required int kind,
    required String content,
    required List<List<String>> tags,
    required int createdAt,
  }) => _make('app_send', {
    'room_id': roomId.value,
    'kind': kind,
    'content': content,
    'tags': tags,
    'created_at': createdAt,
  });
  static FacadeInput welcomePreview({required Hex32 wrapId, required JsonMap rumor, required Hex32 sealPubkey}) =>
      _make('welcome_preview', {'wrap_id': wrapId.value, 'rumor': rumor, 'seal_pubkey': sealPubkey.value});
  static FacadeInput welcomeJoin({required Hex32 wrapId, required JsonMap rumor, required Hex32 sealPubkey}) =>
      _make('welcome_join', {'wrap_id': wrapId.value, 'rumor': rumor, 'seal_pubkey': sealPubkey.value});
  static FacadeInput ingest(NostrEvent event) => _make('ingest', {'event': event.toJson()});
  static FacadeInput obligations() => _make('obligations', {});
  static FacadeInput attemptsBegin({
    required Hex32 obligation,
    required List<int> indexes,
    required int nowMs,
    List<AttemptLimit>? limits,
  }) => _make('attempts_begin', {
    'obligation_id': obligation.value,
    'target_indexes': indexes,
    'now_ms': nowMs,
    if (limits != null)
      'limits': [
        for (final l in limits) {'index': l.index, 'max_event_bytes': l.maxEventBytes, 'reachable': l.reachable},
      ],
  });
  static FacadeInput attemptReport(Hex32 obligation, int index, TargetOutcome outcome, int nowMs) => _make(
    'attempt_report',
    {'obligation_id': obligation.value, 'target_index': index, 'outcome': outcome.toJson(), 'now_ms': nowMs},
  );
  static FacadeInput wakePlan(int nowMs) => _make('wake_plan', {'now_ms': nowMs});
  static FacadeInput advance(RoomId room, int nowMs) => _make('advance', {'room_id': room.value, 'now_ms': nowMs});
  static FacadeInput conformanceSnapshot(RoomId room) => _make('conformance_snapshot', {'room_id': room.value});
  static FacadeInput setClockMs(int ms) => _make('set_clock_ms', {'ms': ms});
  static FacadeInput connectivityRestored(int nowMs) => _make('connectivity_restored', {'now_ms': nowMs});
  static FacadeInput appPublishedAck(List<Hex32> ids) => _make('app_published_ack', {'event_ids': ids});
  static FacadeInput commitRefusalsAck(RoomId room) => _make('commit_refusals_ack', {'room_id': room.value});
  static FacadeInput signComplete(List<JsonMap> results) => _make('sign_complete', {'results': results});
  static FacadeInput recall(RoomId room, List<Hex32> keys) => _make('recall', {'room_id': room.value, 'keys': keys});
}
