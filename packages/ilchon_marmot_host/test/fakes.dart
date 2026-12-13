import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:ilchon_core/ilchon_core.dart';
import 'package:ilchon_marmot_host/ilchon_marmot_host.dart';
import 'package:ilchon_testkit/ilchon_testkit.dart';

const me = 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
const peer = 'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb';
const relay = 'wss://one.example';
const relay2 = 'wss://two.example';
String hexId(int n) => n.toRadixString(16).padLeft(64, '0');
JsonMap clone(JsonMap m) => jsonDecode(jsonEncode(m)) as JsonMap;
JsonMap event(
  int n, {
  int kind = 445,
  int time = 1000,
  String content = '',
  List<List<String>>? tags,
  String pubkey = me,
}) => {
  'id': hexId(n),
  'pubkey': pubkey,
  'created_at': time,
  'kind': kind,
  'tags':
      tags ??
      [
        ['h', peer],
      ],
  'content': content,
  'sig': 'a' * 128,
};
JsonMap room({String lifecycle = 'stable', int epoch = 1, String id = 'ab'}) => {
  'room_id': id,
  'nostr_group_id': peer,
  'epoch': epoch,
  'members': [me, peer],
  'admins': [me],
  'lifecycle': lifecycle,
  'queued_intents': false,
  'name': '',
  'description': '',
  'relays': [relay, relay2],
};
JsonMap obligation(
  int n, {
  String kind = 'app',
  String? roomId = 'ab',
  List<String> relays = const [relay, relay2],
  int created = 1000000,
}) => {
  'id': hexId(n),
  'kind': kind,
  'room_id': roomId,
  'event': event(n),
  'ack_goal': 1,
  'mls': kind == 'commit' ? 'pending' : 'not_applicable',
  'app_event_id': kind == 'app' ? hexId(n + 1000) : null,
  'created_ms': created,
  'targets': [
    for (final r in relays) <String, Object?>{'relay': r, 'status': 'not_attempted', 'attempts': 0, 'due_in_ms': 0},
  ],
  'complete': false,
  'possible_exposure': false,
};
JsonMap delivered(int n, {int seq = 0}) => {
  'id': 'delivered:${n.toRadixString(16)}',
  'type': 'delivered',
  'room_id': 'ab',
  'sender': peer,
  'app_event_id': hexId(n),
  'message_id': n.toRadixString(16),
  'kind': 1,
  'content': 'hello $n',
  'tags': [
    ['seq', '$seq'],
  ],
  'created_at': 1000,
  'epoch': 1,
};

final class FakeFactory implements FacadeFactory {
  JsonMap initial = {
    'rooms': [room()],
    'obligations': <JsonMap>[],
    'revision': 0,
    'next': 10,
    'kp': <JsonMap>[],
    'queued': <JsonMap>[],
  };
  final calls = <(String, JsonMap)>[];
  final errors = <String, List<String>>{};
  final injected = <String, List<JsonMap>>{};
  final dispositions = <String, String>{};
  final inboundEffects = <String, List<JsonMap>>{};
  final inboundEpochs = <String, int>{};
  final dependsOn = <String, String>{};
  final crashBeforeMethod = <String>{};
  final hydration = <String>[];
  final quarantined = <String>[];
  final proofRestoration = <String, List<String>>{};
  final proofUnavailableRooms = <String>{};
  final retainedCommits = <JsonMap>[];
  int? ingestsAtFirstSweep;
  bool generatePackageRequests = false;
  bool requireProof = false;
  bool proofReturnsBundle = false;
  bool repeatProof = false;
  bool busyUpdate = false;
  bool queueSend = false;
  bool planObligationRetries = false;
  Future<void>? advanceDelay;
  Future<void>? roomsDelayOnOpen;
  String api = '1.1';
  String commit = '4df811aea99269b437a6023be9446a5141e93cbe';
  int? wakeDue;
  int? convergeEpoch;
  String? ingestLifecycle;
  int Function() now = () => 1000000;
  int active = 0;
  int maxActive = 0;
  final engines = <FakeEngine>[];
  @override
  Future<FacadeEngine> create() async {
    final engine = FakeEngine(this);
    engines.add(engine);
    return engine;
  }
}

final class FakeEngine implements FacadeEngine {
  FakeEngine(this.owner) : _roomsDelay = owner.roomsDelayOnOpen;
  final FakeFactory owner;
  final Future<void>? _roomsDelay;
  final _ingested = <String>{};
  final _deferred = <String, (Object?, List<JsonMap>)>{};
  late JsonMap state;
  List<JsonMap> get obligations => (state['obligations']! as List).cast<JsonMap>();
  List<JsonMap> get rooms => (state['rooms']! as List).cast<JsonMap>();
  bool _needsProof = false;

  JsonMap _openView() => {
    if (owner.requireProof) 'status': _needsProof ? 'needs_signature' : 'ready',
    'rooms': _needsProof ? [] : rooms,
    'obligations': obligations,
    'sign_requests': [if (_needsProof) state['pending_proof'], ...(state['pending_sign'] as List? ?? [])],
    'quarantined': owner.quarantined.toList(),
    'hydration_rollbacks': _needsProof ? [] : owner.hydration.toList(),
    'dirty': _needsProof,
    'revision': state['revision'],
  };

  @override
  Future<String> call(String method, String inputJson) async {
    owner.active++;
    if (owner.active > owner.maxActive) owner.maxActive = owner.active;
    await Future<void>.microtask(() {});
    try {
      final input = jsonDecode(inputJson) as JsonMap;
      owner.calls.add((method, input));
      if (method == 'advance' && owner.advanceDelay != null) await owner.advanceDelay;
      if (_needsProof && !{'open', 'sign_complete', 'export_state', 'close'}.contains(method)) {
        return '{"ok":false,"code":"not_ready","retry":false,"detail":"not_ready"}';
      }
      if (owner.crashBeforeMethod.remove(method)) throw SimulatedCrash();
      final errors = owner.errors[method];
      if (errors != null && errors.isNotEmpty) {
        final code = errors.first;
        owner.errors[method] = errors.skip(1).toList();
        return jsonEncode({
          'ok': false,
          'code': code,
          'retry': {'transient', 'room_busy'}.contains(code),
          'detail': 'test_error',
        });
      }
      if (method == 'room_self_update' && owner.busyUpdate) {
        return jsonEncode({'ok': false, 'code': 'room_busy', 'retry': true, 'detail': 'commit_delivery_hold'});
      }
      final effects = owner.injected.remove(method) ?? <JsonMap>[];
      Object? value;
      var mutation = false;
      switch (method) {
        case 'info':
          value = <String, Object?>{
            'facade_api': owner.api,
            'facade_build': '0.1.0',
            'mdk_tag': 'v0.17.0',
            'mdk_commit': owner.commit,
            'openmls_commit': '0' * 40,
            'state_format': 1,
            'features': [],
          };
        case 'open':
          final bytes = input['state'] as List?;
          state = bytes == null
              ? clone(owner.initial)
              : jsonDecode(utf8.decode(bytes.cast<int>().skip(26).toList())) as JsonMap;
          _needsProof = owner.requireProof && state['proof_signed'] != true;
          if (_needsProof) {
            state.putIfAbsent(
              'pending_proof',
              () => {
                'request_id': hexId(1),
                'purpose': 'event',
                'unsigned': event(1, kind: 450, time: (input['now_ms']! as int) ~/ 1000)..remove('sig'),
                'recipient': null,
              },
            );
            mutation = true;
          }
          value = _openView();
        case 'export_state':
          value = [
            ...ascii.encode('IMDK'),
            0,
            1,
            ...[for (var i = 0; i < 40; i += 2) int.parse(owner.commit.substring(i, i + 2), radix: 16)],
            ...utf8.encode(jsonEncode(state)),
          ];
        case 'state_revision':
          value = state['revision'];
        case 'close':
          value = null;
        case 'rooms':
          if (_roomsDelay != null) await _roomsDelay;
          final queued = (state['queued']! as List).cast<JsonMap>();
          for (final room in rooms) {
            room['queued_intents'] = queued.any((intent) => intent['room_id'] == room['room_id']);
          }
          value = rooms;
        case 'room':
          value = rooms.firstWhere((r) => r['room_id'] == input['room_id']);
        case 'obligations':
          for (final o in obligations) {
            for (final t in (o['targets']! as List).cast<JsonMap>()) {
              if (t['_due_at'] is int && t['due_in_ms'] != null) {
                t['due_in_ms'] = ((t['_due_at']! as int) - owner.now()).clamp(0, 3600000);
              }
            }
          }
          value = obligations;
        case 'retained_commits':
          value = owner.retainedCommits;
        case 'republish_same_bytes':
          value = <String, Object?>{'staged': false};
        case 'app_send':
          mutation = true;
          final n = state['next']! as int;
          state['next'] = n + 1;
          final o = obligation(n, roomId: input['room_id']! as String);
          (o['event']! as JsonMap)['content'] = input['content'];
          if (owner.queueSend) {
            (state['queued']! as List).add(o);
          } else {
            obligations.add(o);
          }
          value = <String, Object?>{
            'app_event_id': o['app_event_id'],
            'queued': owner.queueSend,
            'obligations': owner.queueSend ? [] : [o],
            'effects': effects,
            'sign_requests': [],
          };
        case 'attempts_begin':
          mutation = true;
          final o = obligations.firstWhere((o) => o['id'] == input['obligation_id']);
          final fan = {'welcome', 'key_package', 'relay_list', 'deletion'}.contains(o['kind']);
          final results = <JsonMap>[];
          for (final index in (input['target_indexes']! as List).cast<int>()) {
            final t = (o['targets']! as List)[index] as JsonMap;
            if (t['status'] == 'attempting' && !fan) o['possible_exposure'] = true;
            t['attempts'] = (t['attempts']! as int) + 1;
            if (!fan) {
              t['status'] = 'attempting';
              final delay = (30000 * (1 << ((t['attempts']! as int) - 1).clamp(0, 7))).clamp(30000, 3600000);
              t['due_in_ms'] = delay;
              t['_due_at'] = owner.now() + delay;
            }
            results.add({'index': index, 'status': t['status'], 'refused': false, 'held': false});
          }
          value = <String, Object?>{'persist_required': !fan, 'targets': results};
        case 'attempt_report':
          mutation = true;
          final o = obligations.firstWhere((o) => o['id'] == input['obligation_id']);
          final t = (o['targets']! as List)[input['target_index']! as int] as JsonMap;
          final outcome = input['outcome']! as JsonMap;
          final accepted = (outcome['result']! as String).startsWith('accepted');
          final terminal =
              outcome['result'] == 'rejected' &&
              {'blocked', 'invalid', 'pow', 'restricted', 'unsupported'}.contains(outcome['prefix']);
          final fan = {'welcome', 'key_package', 'relay_list', 'deletion'}.contains(o['kind']);
          final exposed = o['possible_exposure'] == true;
          t['status'] = accepted
              ? 'accepted'
              : fan
              ? 'attempted_failed'
              : terminal && !exposed
              ? 'failed'
              : outcome['result'] == 'not_sent' && !exposed
              ? 'retryable_unavailable'
              : 'possibly_exposed';
          if (t['status'] == 'possibly_exposed') o['possible_exposure'] = true;
          final attempts = t['attempts']! as int;
          final delay =
              !fan && (outcome['result'] == 'not_sent' || {'rate_limited', 'auth_required'}.contains(outcome['prefix']))
              ? 5000
              : (30000 * (1 << (attempts - 1))).clamp(30000, 3600000);
          t['due_in_ms'] = accepted || t['status'] == 'failed' ? null : delay;
          t['_due_at'] = owner.now() + delay;
          final targets = (o['targets']! as List).cast<JsonMap>();
          final any = targets.any((t) => t['status'] == 'accepted');
          o['complete'] = targets.every((t) => {'accepted', 'failed', 'policy_prohibited'}.contains(t['status']));
          if (o['kind'] == 'commit' && any && o['mls'] == 'pending') {
            o['mls'] = 'confirmed';
            final room = rooms.firstWhere((r) => r['room_id'] == o['room_id']);
            room['lifecycle'] = 'stable';
            room['epoch'] = (room['epoch']! as int) + 1;
            obligations.addAll((state.remove('held_welcomes') as List? ?? <JsonMap>[]).cast<JsonMap>());
          }
          if (o['kind'] == 'commit' && o['complete'] == true && !any && !exposed) {
            o['mls'] = 'rolled_back';
            rooms.firstWhere((r) => r['room_id'] == o['room_id'])['lifecycle'] = 'stable';
          }
          if (o['kind'] == 'app' && any) {
            effects.add({
              'id': 'own_published:${o['app_event_id']}',
              'type': 'own_published',
              'room_id': o['room_id'],
              'app_event_id': o['app_event_id'],
            });
          }
          if (o['kind'] == 'app' && o['complete'] == true && !any) {
            effects.add({
              'id': 'own_failed:${o['app_event_id']}',
              'type': 'own_failed',
              'room_id': o['room_id'],
              'app_event_id': o['app_event_id'],
            });
          }
          if (o['complete'] == true && (o['kind'] != 'app' || !any)) obligations.remove(o);
          value = <String, Object?>{'obligations': obligations, 'effects': effects};
        case 'app_published_ack':
          mutation = true;
          obligations.removeWhere((o) => (input['event_ids']! as List).contains(o['id']) && o['complete'] == true);
        case 'advance':
          mutation = true;
          owner.wakeDue = null;
          final group = rooms.firstWhere((r) => r['room_id'] == input['room_id'])['nostr_group_id'];
          _deferred.removeWhere((id, pending) {
            if (pending.$1 != group || !_ingested.contains(owner.dependsOn[id])) return false;
            effects.addAll(pending.$2);
            return true;
          });
          if (owner.convergeEpoch != null) {
            rooms.first['epoch'] = owner.convergeEpoch;
            rooms.first['lifecycle'] = 'stable';
          }
          final roomId = input['room_id'];
          final waitingForRelay = obligations.any(
            (o) =>
                o['room_id'] == roomId &&
                {'app', 'commit', 'proposal'}.contains(o['kind']) &&
                !(o['targets']! as List).cast<JsonMap>().any((t) => t['status'] == 'accepted'),
          );
          if (!waitingForRelay) {
            final queued = (state['queued']! as List).cast<JsonMap>();
            obligations.addAll(queued.where((o) => o['room_id'] == roomId));
            queued.removeWhere((o) => o['room_id'] == roomId);
          }
          value = <String, Object?>{'obligations': obligations, 'effects': effects};
        case 'connectivity_restored':
          mutation = true;
          for (final o in obligations) {
            if ((o['targets']! as List).any((t) => (t as JsonMap)['status'] == 'accepted')) continue;
            for (final t in (o['targets']! as List).cast<JsonMap>()) {
              if ({'possibly_exposed', 'retryable_unavailable'}.contains(t['status'])) {
                t['due_in_ms'] = 0;
                t['_due_at'] = owner.now();
              }
            }
          }
          value = <String, Object?>{'woken': 0};
        case 'wake_plan':
          value = owner.wakeDue == null
              ? <JsonMap>[]
              : <JsonMap>[
                  {
                    'room_id': 'ab',
                    'due_in_ms': (owner.wakeDue! - owner.now()).clamp(0, 3600000),
                    'why': 'convergence',
                  },
                ];
          final plan = value as List<JsonMap>;
          for (final o in (state['queued']! as List).cast<JsonMap>()) {
            final existing = plan.where((p) => p['room_id'] == o['room_id']).firstOrNull;
            if (existing != null && (existing['due_in_ms']! as int) <= 400) continue;
            plan.remove(existing);
            plan.add({'room_id': o['room_id'], 'due_in_ms': 400, 'why': 'queued'});
          }
          if (owner.planObligationRetries) {
            for (final o in obligations) {
              for (final target in (o['targets']! as List).cast<JsonMap>()) {
                final dueAt = target['_due_at'] as int?;
                final delay = target['due_in_ms'] as int?;
                if (delay == null) continue;
                final due = dueAt == null ? delay : (dueAt - owner.now()).clamp(0, 3600000);
                final existing = plan.where((p) => p['room_id'] == o['room_id']).firstOrNull;
                if (existing != null && (existing['due_in_ms']! as int) <= due) continue;
                plan.remove(existing);
                plan.add({'room_id': o['room_id'], 'due_in_ms': due, 'why': 'retry'});
              }
            }
          }
        case 'ingest':
          mutation = true;
          final e = input['event']! as JsonMap;
          final epoch = owner.inboundEpochs[e['id']];
          if (epoch != null) {
            final group = (e['tags']! as List).cast<List<Object?>>().firstWhere((tag) => tag.first == 'h')[1];
            rooms.firstWhere((r) => r['nostr_group_id'] == group)['epoch'] = epoch;
          }
          if (owner.ingestLifecycle != null) rooms.first['lifecycle'] = owner.ingestLifecycle;
          final id = e['id']! as String;
          final inbound = owner.inboundEffects[id] ?? <JsonMap>[];
          final dependency = owner.dependsOn[id];
          var disposition = owner.dispositions[id] ?? 'processed';
          if (dependency != null && !_ingested.contains(dependency)) {
            final group = (e['tags']! as List).cast<List<Object?>>().firstWhere((tag) => tag.first == 'h')[1];
            _deferred[id] = (group, inbound);
            disposition = 'deferred';
          } else {
            _ingested.add(id);
            effects.addAll(inbound);
          }
          value = <String, Object?>{
            'disposition': disposition,
            'lineage': disposition == 'deferred' ? 'uncontested' : null,
            'obligations': obligations,
            'effects': effects,
          };
        case 'recall':
          mutation = true;
          final dropped = <String>[];
          for (final list in [obligations, (state['queued']! as List).cast<JsonMap>()]) {
            list.removeWhere((o) {
              final take =
                  o['kind'] == 'app' &&
                  o['room_id'] == input['room_id'] &&
                  (input['keys']! as List).contains(o['app_event_id']) &&
                  (o['targets']! as List).every((t) => (t as JsonMap)['attempts'] == 0);
              if (take) dropped.add(o['app_event_id']! as String);
              return take;
            });
          }
          value = <String, Object?>{'dropped': dropped};
        case 'room_self_update' || 'room_retry_parked' || 'room_invite':
          mutation = true;
          final id = input['room_id']! as String;
          final room = rooms.firstWhere((r) => r['room_id'] == id);
          room['lifecycle'] = 'pending_publish';
          final o = obligation(state['next']! as int, kind: 'commit', roomId: id);
          state['next'] = (state['next']! as int) + 1;
          obligations.add(o);
          value = <String, Object?>{
            'obligations': [o],
            'effects': effects,
            if (method != 'room_retry_parked') 'sign_requests': <JsonMap>[],
          };
        case 'room_forget':
          mutation = true;
          rooms.removeWhere((r) => r['room_id'] == input['room_id']);
          obligations.removeWhere((o) => o['room_id'] == input['room_id']);
        case 'commit_refusals_ack':
          mutation = true;
        case 'welcome_preview':
          value = <String, Object?>{
            'room_id': 'cd',
            'epoch': 1,
            'inviter': input['seal_pubkey'],
            'name': '',
            'description': 'tag',
            'admins': [input['seal_pubkey']],
            'relays': [relay],
            'members': [me, peer],
            'components': [],
            'key_package_event': null,
          };
        case 'welcome_join':
          mutation = true;
          rooms.add(room(id: 'cd'));
          value = <String, Object?>{'room_id': 'cd', 'obligations': [], 'effects': effects};
        case 'room_create':
          mutation = true;
          final newRoom = room(id: 'cd')..['relays'] = input['relays'];
          rooms.add(newRoom);
          final inboxes = input['inbox_targets']! as JsonMap;
          final n = state['next']! as int;
          state['next'] = n + 1;
          final request = <String, Object?>{
            'request_id': hexId(n),
            'purpose': 'welcome_wrap',
            'unsigned': event(n, kind: 444, content: input['description']! as String)..remove('sig'),
            'recipient': inboxes.keys.single,
          };
          (state.putIfAbsent('pending_sign', () => <JsonMap>[])! as List).add(request);
          state['welcome_plan'] = {'room_id': newRoom['room_id'], 'relays': inboxes.values.single};
          value = <String, Object?>{
            'room_id': newRoom['room_id'],
            'sign_requests': [request],
            'effects': effects,
          };
        case 'key_package_check':
          value = <String, Object?>{
            'ok': true,
            'reasons': [],
            'key_package_ref': me,
            'not_after': 99999999,
            'last_resort': true,
            'components': [],
          };
        case 'key_packages':
          value = state['kp'];
        case 'key_package_publish':
          mutation = true;
          final n = 500 + (state['kp']! as List).length;
          (state['kp']! as List).add({
            'event_id': hexId(n),
            'ref': hexId(n),
            'slot_d': input['slot_d'],
            'not_after': 99999999,
            'state': 'pending',
          });
          final requests = <JsonMap>[];
          if (owner.generatePackageRequests) {
            final unsigned = event(
              n,
              kind: 30443,
              tags: [
                ['d', input['slot_d']! as String],
              ],
            )..remove('sig');
            final request = <String, Object?>{
              'request_id': hexId(n),
              'purpose': 'event',
              'unsigned': unsigned,
              'recipient': null,
            };
            (state.putIfAbsent('pending_sign', () => <JsonMap>[])! as List).add(request);
            (state.putIfAbsent('package_targets', () => <String, Object?>{})! as JsonMap)[hexId(n)] = input['targets'];
            requests.add(request);
          }
          value = <String, Object?>{
            'sign_requests': requests,
            'key_package_ref': hexId(n),
            'created_at': input['created_at'],
          };
        case 'sign_complete':
          mutation = true;
          if (_needsProof) {
            final proof = state['pending_proof']! as JsonMap;
            final signed = (input['results']! as List).cast<JsonMap>().single;
            if (signed['request_id'] != proof['request_id'] || signed['sig'] != 'a' * 128) {
              return '{"ok":false,"code":"bad_input","retry":false,"detail":"test_error"}';
            }
            if (!owner.repeatProof) {
              state.remove('pending_proof');
              state['proof_signed'] = true;
              rooms.removeWhere((room) => owner.proofUnavailableRooms.contains(room['room_id']));
              _needsProof = false;
            }
            final completed = owner.proofReturnsBundle && !_needsProof
                ? <String, Object?>{'obligations': obligations, 'sign_requests': state['pending_sign'] ?? []}
                : _openView();
            if (!_needsProof) completed.addAll(owner.proofRestoration);
            value = completed..['effects'] = effects;
            break;
          }
          final pending = (state['pending_sign']! as List).cast<JsonMap>();
          final staged = <JsonMap>[];
          for (final signed in (input['results']! as List).cast<JsonMap>()) {
            final id = signed['request_id']! as String;
            final request = pending.firstWhere((p) => p['request_id'] == id);
            final JsonMap o;
            if (request['purpose'] == 'welcome_wrap') {
              final plan = state.remove('welcome_plan')! as JsonMap;
              final wrap = signed['wrap']! as JsonMap;
              o = obligation(
                int.parse(wrap['id']! as String, radix: 16),
                kind: 'welcome',
                roomId: plan['room_id']! as String,
                relays: (plan['relays']! as List).cast<String>(),
              )..['event'] = wrap;
            } else {
              final targets = (state['package_targets']! as JsonMap).remove(id)! as List;
              o = obligation(
                int.parse(id, radix: 16),
                kind: 'key_package',
                roomId: null,
                relays: targets.cast<String>(),
              )..['event'] = {...(request['unsigned']! as JsonMap), 'sig': signed['sig']};
            }
            staged.add(o);
            obligations.add(o);
            pending.remove(request);
          }
          value = <String, Object?>{'obligations': staged, 'effects': effects, 'sign_requests': pending};
        case 'key_package_retire':
          mutation = true;
          for (final k in (state['kp']! as List).cast<JsonMap>()) {
            k['state'] = k['event_id'] == input['event_id'] ? 'retired' : 'current';
            if (k['state'] == 'retired') k['retired_ms'] = owner.now();
          }
          obligations.removeWhere((o) => o['id'] == input['event_id']);

        case 'key_package_sweep':
          owner.ingestsAtFirstSweep ??= owner.calls.where((c) => c.$1 == 'ingest').length;
          mutation = true;
          (state['kp']! as List).removeWhere(
            (k) => (k as JsonMap)['state'] == 'retired' && owner.now() - (k['retired_ms']! as int) >= 86400000,
          );
          value = <String, Object?>{'deleted': 0};
        case 'relay_lists_prepare':
          mutation = true;
          value = <String, Object?>{'sign_requests': []};
        default:
          throw StateError('Fake has no $method');
      }
      if (mutation) {
        state['revision'] = (state['revision']! as int) + 1;
        if (value is JsonMap) value.addAll({'dirty': true, 'revision': state['revision']});
      }
      return jsonEncode({'ok': true, 'value': value});
    } finally {
      owner.active--;
    }
  }
}

final class FakePool implements RelayPool, RelayReconnect {
  int wakeCount = 0;

  @override
  void wakeDisconnectedRelays() => wakeCount++;

  final controller = StreamController<RelaySignal>.broadcast(sync: true);
  final open = <String>{};
  final published = <(String, NostrEvent)>[];
  final subscriptions = <(String, String, JsonMap)>[];
  final unsubscriptions = <(String, String)>[];
  final reads = <RelayRead>[];
  final idReads = <RelayRead>[];
  final queries = <(List<String>, JsonMap)>[];
  Future<RelayRead>? pendingRead;
  final connections = <Set<String>>[];
  void Function(String, NostrEvent)? onPublish;
  bool failNextPublish = false;
  @override
  Stream<RelaySignal> get signals => controller.stream;
  @override
  bool isOpen(String r) => open.contains(r);
  @override
  int? maxEventBytes(String r) => null;
  @override
  Future<void> connect(Set<String> relays) async {
    connections.add(Set.of(relays));
  }

  void emit(RelaySignal s) {
    if (s is RelayOpened) open.add(s.relay);
    if (s is RelayDisconnected) open.remove(s.relay);
    controller.add(s);
  }

  @override
  bool publish(String r, NostrEvent e) {
    if (!isOpen(r)) return false;
    if (failNextPublish) {
      failNextPublish = false;
      return false;
    }
    published.add((r, e));
    onPublish?.call(r, e);
    return true;
  }

  @override
  void subscribe(String r, String id, JsonMap filter) {
    subscriptions.add((r, id, filter));
  }

  @override
  void unsubscribe(String r, String id) => unsubscriptions.add((r, id));
  @override
  Future<RelayRead> query(List<String> relays, JsonMap filter, {required Duration timeout}) async {
    queries.add((List.of(relays), clone(filter)));
    if (filter.containsKey('ids') && idReads.isNotEmpty) return idReads.removeAt(0);
    final pending = pendingRead;
    pendingRead = null;
    if (pending != null) return pending;
    return reads.isEmpty ? const RelayRead([], completed: true) : reads.removeAt(0);
  }

  @override
  Future<void> close() async {
    open.clear();
  }
}

final class FakeIdentity implements HostIdentity {
  String publicKey = me;
  String welcomeSender = peer;
  @override
  String get pubkey => publicKey;
  @override
  bool unlocked = true;
  bool canUnwrap = true;
  Completer<void>? unlockGate;
  void Function(List<SignRequest>)? beforeSign;
  @override
  Future<void> waitUntilUnlocked() async {
    await unlockGate?.future;
  }

  @override
  Future<List<JsonMap>> sign(List<SignRequest> requests) async {
    beforeSign?.call(requests);
    if (!unlocked) return [];
    return [
      for (final r in requests)
        {
          'request_id': r.fields['request_id'],
          if (r.fields['purpose'] == 'welcome_wrap')
            'wrap': event(
              int.parse(r.fields['request_id']! as String, radix: 16) + 10000,
              kind: 1059,
              tags: [
                ['p', r.fields['recipient']! as String],
              ],
            )
          else
            'sig': 'a' * 128,
        },
    ];
  }

  @override
  Future<JsonMap?> unwrap(NostrEvent wrap) async => canUnwrap
      ? {
          'wrap_id': wrap.id,
          'rumor': {...wrap.fields}
            ..remove('sig')
            ..['kind'] = 444,
          'seal_pubkey': welcomeSender,
        }
      : null;
}

final class FakeCodec implements StateCodec {
  @override
  Future<Uint8List> compress(Uint8List state) async => state;
  @override
  Future<Uint8List> decompress(Uint8List state) async => state;
}

final class FakeLock implements ProfileLock {
  @override
  bool supported = true;
  @override
  bool held = true;
  @override
  bool lost = false;
  @override
  Future<bool> verifyHeld() async => held && !lost;
}

final class FakeLifecycle implements HostLifecycle {
  final controller = StreamController<LifecycleSignal>.broadcast(sync: true);
  int reloads = 0;
  @override
  Stream<LifecycleSignal> get signals => controller.stream;
  @override
  void reload() {
    reloads++;
  }
}

final class Rig {
  final factory = FakeFactory();
  final pool = FakePool();
  final kv = MemorySecureKv();
  final clock = VirtualClock(const Instant(1000000));
  final identity = FakeIdentity();
  final lock = FakeLock();
  final lifecycle = FakeLifecycle();
  final observer = FakeObserver();
  StateCodec stateCodec = FakeCodec();
  late MarmotNetwork network;
  SecureKv? hostStore;
  Rig() {
    factory.now = () => clock.now().epochMs;
    fresh();
  }
  MarmotNetwork fresh({
    int pageLimit = 500,
    List<String>? writeRelays,
    Clock? hostClock,
    bool resetChannelsOnStart = false,
  }) => network = MarmotNetwork(
    factory: factory,
    relays: pool,
    store: hostStore ?? kv,
    clock: hostClock ?? clock,
    entropy: SeededEntropy('host'),
    identity: identity,
    codec: stateCodec,
    digest: FakeDigest(),
    profileLock: lock,
    lifecycle: lifecycle,
    writeRelays: writeRelays ?? [relay, relay2],
    lookupRelays: [relay],
    pageLimit: pageLimit,
    observer: observer,
    resetChannelsOnStart: resetChannelsOnStart,
  );
  Future<void> start() async {
    fresh();
    await network.start(lockHeld: true);
  }

  Future<void> settle() async {
    for (var i = 0; i < 12; i++) {
      await clock.pump();
      await network.idle;
    }
  }

  Future<JsonMap> json(String key) async => jsonDecode(utf8.decode((await kv.get(key))!)) as JsonMap;
  Future<void> put(String key, JsonMap value) =>
      kv.write([Put(key, Uint8List.fromList(utf8.encode(jsonEncode(value))))]);
  Future<void> dispose() async {
    await network.stop();
    await pool.controller.close();
    await lifecycle.controller.close();
  }
}

final class FakeDigest implements HostDigest {
  @override
  Future<String> sha256(Uint8List bytes) async => hexId(bytes.fold<int>(0, (a, b) => (a * 31 + b) & 0x7fffffff));
}

final class SimulatedCrash extends Error {}

final class CrashKv implements SecureKv {
  CrashKv(this.inner);
  final SecureKv inner;
  final getCalls = <String>[];
  void Function(String)? beforeGet;
  bool Function(List<KvOp>)? before;
  bool Function(List<KvOp>)? after;
  @override
  Future<Uint8List?> get(String key) async {
    getCalls.add(key);
    beforeGet?.call(key);
    return inner.get(key);
  }

  @override
  Future<List<String>> keys({String prefix = ''}) => inner.keys(prefix: prefix);
  @override
  Future<void> write(List<KvOp> ops, {Uint8List? expect}) async {
    if (before?.call(ops) == true) {
      before = null;
      throw SimulatedCrash();
    }
    await inner.write(ops, expect: expect);
    if (after?.call(ops) == true) {
      after = null;
      throw SimulatedCrash();
    }
  }
}

final class FakeObserver implements HostObserver {
  final diagnostics = <HostDiagnostic>[];
  final measurements = <HostMeasurement>[];
  @override
  void diagnostic(HostDiagnostic code) => diagnostics.add(code);
  @override
  void measured(HostMeasurement measurement) => measurements.add(measurement);
}

final class BudgetCodec implements StateCodec {
  BudgetCodec(this.size);
  final int size;
  @override
  Future<Uint8List> compress(Uint8List state) async {
    final bytes = Uint8List(size);
    ByteData.sublistView(bytes).setUint32(0, state.length);
    bytes.setRange(4, 4 + state.length, state);
    return bytes;
  }

  @override
  Future<Uint8List> decompress(Uint8List bytes) async => bytes.sublist(4, 4 + ByteData.sublistView(bytes).getUint32(0));
}
