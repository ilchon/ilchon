@TestOn('vm')
@Tags(['host-unit'])
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:ilchon_marmot_host/src/boundary.dart';
import 'package:test/test.dart';

void main() {
  final fixture = jsonDecode(_vectorFile().readAsStringSync()) as Map<String, dynamic>;
  final vectors = fixture['cases'] as Map<String, dynamic>;
  test('rooms reports a non-retryable not_ready error before the open proof is signed', () {
    final error = fixture['not_ready'] as Map<String, dynamic>;
    expect(FacadeBoundary.parseOutput('rooms', jsonEncode(error)).toJson(), error);
    expect(() => FacadeBoundary.parseOutput('rooms', jsonEncode({...error, 'retry': true})), throwsFormatException);
  });
  test('welcome preview accepts the released component set with checked IDs', () {
    final output = vectors['welcome_preview']['output'] as Map<String, dynamic>;
    final value = output['value'] as Map<String, dynamic>;
    final preview = {
      ...output,
      'value': {
        ...value,
        'components': {'ids': value['components']},
      },
    };
    expect(FacadeBoundary.parseOutput('welcome_preview', jsonEncode(preview)).toJson(), preview);
    expect(
      () => FacadeBoundary.parseOutput(
        'welcome_preview',
        jsonEncode({
          ...output,
          'value': {
            ...value,
            'components': {
              'ids': ['invalid'],
            },
          },
        }),
      ),
      throwsFormatException,
    );
  });
  test('released ingest outcomes use the same dispositions as other facades', () {
    final output = vectors['ingest']['output'] as Map<String, dynamic>;
    final value = output['value'] as Map<String, dynamic>;
    for (final (wire, disposition, lineage) in [
      ('ignored:Duplicate', 'duplicate', null),
      ('ignored:OwnEcho', 'duplicate', null),
      ('ignored:UnknownGroup', 'ignored:unknown_group', null),
      ('deferred', 'deferred', 'ContestedFork'),
    ]) {
      final raw = {
        ...output,
        'value': {...value, 'disposition': wire, 'lineage': lineage},
      };
      final parsed = FacadeBoundary.parseOutput('ingest', jsonEncode(raw)).value as JsonMap;
      expect(parsed['disposition'], disposition);
      expect(parsed['lineage'], lineage == null ? null : 'contested_fork');
    }
  });
  test('각 함수의 입력과 성공 및 오류 봉투가 왕복한다', () {
    for (final entry in vectors.entries) {
      final vector = entry.value as Map<String, dynamic>;
      final input = jsonEncode(vector['input']);
      final output = jsonEncode(vector['output']);
      final error = jsonEncode(fixture['error']);
      FacadeBoundary.validateInput(entry.key, vector['input'] as JsonMap);
      expect(FacadeBoundary.parseInput(entry.key, input).toJson(), jsonDecode(input), reason: entry.key);
      expect(FacadeBoundary.parseOutput(entry.key, output).toJson(), jsonDecode(output), reason: entry.key);
      expect(FacadeBoundary.parseOutput(entry.key, error).toJson(), jsonDecode(error), reason: entry.key);
    }
  });
  test('large state bytes stay immutable and serialize as an open request array', () {
    final bytes = Uint8List(256 * 1024)
      ..setAll(0, ascii.encode('IMDK'))
      ..[5] = 1
      ..last = 255;
    final blob = StateBlob.fromBytes(bytes);
    final encoded = jsonEncode(bytes);
    bytes.last = 0;
    expect(blob.format, 1);
    expect(blob.bytes.last, 255);
    expect(blob.bytes, same(blob.toJson()));
    expect(() => blob.bytes[0] = 0, throwsUnsupportedError);
    expect(jsonEncode(blob), encoded);
    final request = FacadeRequests.open(state: blob, nowMs: 0, identityPubkey: Hex32('a' * 64));
    expect(jsonEncode(request.fields['state']), encoded);
    FacadeBoundary.validateInput('open', {...request.fields, 'state': blob.bytes});
    final output = FacadeBoundary.parseOutput('export_state', '{"ok":true,"value":$encoded,"extra":[1]}');
    final exported = output.value! as Uint8List;
    expect(jsonEncode(exported), encoded);
    expect(() => exported[0] = 0, throwsUnsupportedError);
    expect(() => output.fields['value'] = null, throwsUnsupportedError);
    expect(() => (output.fields['extra']! as List)[0] = 2, throwsUnsupportedError);
  });
  test('invalid headers, methods and non-byte arrays are rejected before conversion', () {
    expect(() => StateBlob.fromBytes(Uint8List(25)), throwsFormatException);
    expect(() => StateBlob.fromBytes(Uint8List(26)), throwsFormatException);
    expect(() => FacadeBoundary.validateInput('unknown', {}), throwsFormatException);
    for (final bad in [-1, 256, 1.5, '1', null]) {
      final input = <String, Object?>{
        'state': [0, bad],
        'now_ms': 0,
        'identity_pubkey': 'a' * 64,
      };
      expect(() => FacadeBoundary.validateInput('open', input), throwsFormatException);
      expect(() => FacadeBoundary.parseInput('open', jsonEncode(input)), throwsFormatException);
      final output = jsonEncode({'ok': true, 'value': input['state']});
      expect(() => FacadeBoundary.parseOutput('export_state', output), throwsFormatException);
    }
  });
  test('필수 필드, 종류, 바이트와 열거형이 잘못되면 거부한다', () {
    expect(() => Hex32('A' * 64), throwsFormatException);
    expect(() => RoomId(''), throwsFormatException);
    expect(
      () => FacadeBoundary.parseInput('open', '{"state":[256],"now_ms":0,"identity_pubkey":"${'a' * 64}"}'),
      throwsFormatException,
    );
    expect(
      () => FacadeBoundary.parseInput(
        'attempt_report',
        '{"obligation_id":"${'a' * 64}","target_index":0,"outcome":{"result":"surprise"},"now_ms":0}',
      ),
      throwsFormatException,
    );
    expect(() => FacadeBoundary.parseOutput('info', '{"ok":true,"value":{}}'), throwsFormatException);
    expect(
      () => FacadeBoundary.parseOutput(
        'close',
        '{"ok":false,"code":"bad_input","retry":true,"detail":"invalid_argument"}',
      ),
      throwsFormatException,
    );
  });
  test('중첩된 이벤트, 의무, 서명 요청과 효과를 검증한다', () {
    final h = 'a' * 64;
    final event = <String, Object?>{
      'id': h,
      'pubkey': h,
      'created_at': 1,
      'kind': 445,
      'tags': <List<String>>[],
      'content': '',
      'sig': 'a' * 128,
    };
    final obligation = <String, Object?>{
      'id': h,
      'kind': 'app',
      'room_id': 'ab',
      'event': event,
      'ack_goal': 1,
      'mls': 'not_applicable',
      'app_event_id': h,
      'created_ms': 1000,
      'targets': [
        {'relay': 'wss://relay.example', 'status': 'not_attempted', 'attempts': 0, 'due_in_ms': 0},
      ],
      'complete': false,
      'possible_exposure': false,
    };
    final unsigned = Map<String, Object?>.from(event)..remove('sig');
    final request = {'request_id': h, 'purpose': 'event', 'unsigned': unsigned, 'recipient': null};
    final effect = {'id': 'own_published:$h', 'type': 'own_published', 'room_id': 'ab', 'app_event_id': h};
    final value = {
      'obligations': [obligation],
      'effects': [effect],
      'sign_requests': [request],
      'dirty': true,
      'revision': 1,
    };
    final payload = jsonEncode({'ok': true, 'value': value});
    expect(FacadeBoundary.parseOutput('sign_complete', payload).toJson(), jsonDecode(payload));
    event['sig'] = 'short';
    expect(
      () => FacadeBoundary.parseOutput('sign_complete', jsonEncode({'ok': true, 'value': value})),
      throwsFormatException,
    );
  });
  test('typed room and target values validate and serialize boundary shapes', () {
    expect(TargetOutcome.rejected('rate_limited').toJson(), {'result': 'rejected', 'prefix': 'rate_limited'});
    expect(() => TargetOutcome.rejected('private reason'), throwsFormatException);
    final request = FacadeRequests.appSend(
      roomId: RoomId('abcdef'),
      kind: 1,
      content: 'x',
      tags: [
        ['seq', '1'],
      ],
      createdAt: 2,
    );
    expect(request.fields, {
      'room_id': 'abcdef',
      'kind': 1,
      'content': 'x',
      'tags': [
        ['seq', '1'],
      ],
      'created_at': 2,
    });
  });
  test('unknown optional fields survive but invalid effect ids and package slots are refused', () {
    final h = 'a' * 64;
    final close = FacadeBoundary.parseOutput('close', '{"ok":true,"value":null,"future":1}');
    expect((close.toJson()! as Map)['future'], 1);
    expect(
      () => FacadeEffect.fromJson({'id': 'wrong', 'type': 'own_published', 'room_id': 'ab', 'app_event_id': h}),
      throwsFormatException,
    );
    expect(
      () => KeyPackageEvent.fromJson({
        'id': h,
        'pubkey': h,
        'kind': 30443,
        'created_at': 0,
        'tags': [
          ['d', 'short'],
        ],
        'content': '',
        'sig': 'a' * 128,
      }),
      throwsFormatException,
    );
  });
}

File _vectorFile() {
  const path = 'spec/mdk/boundary_vectors.json';
  for (final root in ['.', '../..']) {
    final file = File('$root/$path');
    if (file.existsSync()) return file;
  }
  throw StateError('Cannot locate $path from ${Directory.current.path}');
}
