import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:test/test.dart';

import '../i18n_migrate.dart';

/// Independently counts message entries in a decoded ARB map, excluding `@` metadata keys.
Set<String> _messageKeys(Map<String, dynamic> arb) => {
  for (final key in arb.keys)
    if (!key.startsWith('@')) key,
};

Map<String, dynamic> _entry({
  required String key,
  required String ko,
  required String en,
  Object? ja,
  List<String> placeholders = const [],
  String screen = '시작 / 開始',
}) => {
  'key': key,
  'ko': ko,
  'en': en,
  'ja': ja,
  'placeholders': placeholders,
  'screen': screen,
  'where': 'test',
  'safety': 'none',
};

Directory _tempDir(String prefix) {
  final dir = Directory.systemTemp.createTempSync(prefix);
  addTearDown(() {
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  });
  return dir;
}

void main() {
  group('toArbKey', () {
    test('joins namespace and upper-cased dotted segments', () {
      expect(toArbKey('shell.storageDamagedTitle'), 'shellStorageDamagedTitle');
      expect(toArbKey('connect.err.expired'), 'connectErrExpired');
      expect(toArbKey('room.reqErrRange'), 'roomReqErrRange');
    });

    test('applies explicit overrides for outside and underscored keys', () {
      expect(toArbKey('_outside.crash.title'), 'shellCrashTitle');
      expect(toArbKey('_outside.copylog.copy'), 'uiCopyLogCopy');
      expect(toArbKey('settings.relayWarn_noInfo'), 'settingsRelayWarnNoInfo');
    });

    test('rejects unsupported namespaces and reports the source key', () {
      expect(
        () => toArbKey('other.greeting'),
        throwsA(
          isA<MigrationError>()
              .having((e) => e.message, 'message', contains('other'))
              .having((e) => e.message, 'message', contains('other.greeting')),
        ),
      );
    });

    test('rejects invalid segments without an explicit override', () {
      expect(
        () => toArbKey('settings.bad_name'),
        throwsA(isA<MigrationError>().having((e) => e.message, 'message', contains('settings.bad_name'))),
      );
      expect(
        () => toArbKey('shell'),
        throwsA(isA<MigrationError>().having((e) => e.message, 'message', contains('shell'))),
      );
    });

    test('rejects target keys that collide with reserved identifiers', () {
      expect(
        () => toArbKey('ui.of', overrides: {'ui.of': 'localeName'}),
        throwsA(isA<MigrationError>().having((e) => e.message, 'message', contains('ui.of'))),
      );
    });
  });

  group('escapeIcuMessage', () {
    test('doubles apostrophes and escapes stray braces while keeping placeholders and newlines', () {
      expect(escapeIcuMessage("Stored data can't be read", const {}), "Stored data can''t be read");
      expect(escapeIcuMessage('Line 1\nLine 2', const {}), 'Line 1\nLine 2');
      expect(escapeIcuMessage('Hello {name}, literal { and }', const {'name'}), "Hello {name}, literal '{' and '}'");
    });
  });

  group('migrateTable validation and formatting', () {
    test('produces sorted keys, Korean screen descriptions, placeholder types, and ja fallback', () {
      final table = <String, dynamic>{
        'keys': [
          _entry(
            key: 'room.reqErrRange',
            ko: '이 지갑은 {min}~{max} sats만 받아요.',
            en: 'This wallet takes {max} down to {min} sats.',
            ja: '{min}〜{max} sats のみ受け取れます。',
            placeholders: const ['max', 'min'],
            screen: '거래방 / 取引ルーム',
          ),
          _entry(
            key: 'board.previewBuy',
            ko: '{amount}어치를 시세 {fee}에 사요',
            en: 'Buying {amount} at {fee}',
            ja: null,
            placeholders: const ['amount', 'fee'],
            screen: '조건 올리기 / 条件登録',
          ),
          _entry(
            key: 'shell.bootErrorTitle',
            ko: '시작하지 못했어요',
            en: "Couldn't start",
            ja: '起動できませんでした',
            screen: '시작 / 起動',
          ),
        ],
      };

      final result = migrateTable(table, overrides: const {}, checkUnusedOverrides: false);
      expect(result.entryCount, 3);
      expect(result.jaFallbackKeys, ['board.previewBuy']);
      expect(result.koArb.endsWith('\n'), isTrue);
      expect(result.enArb.endsWith('\n'), isTrue);
      expect(result.jaArb.endsWith('\n'), isTrue);

      final ko = jsonDecode(result.koArb) as Map<String, dynamic>;
      final en = jsonDecode(result.enArb) as Map<String, dynamic>;
      final ja = jsonDecode(result.jaArb) as Map<String, dynamic>;

      expect(ko['@@locale'], 'ko');
      expect(en['@@locale'], 'en');
      expect(ja['@@locale'], 'ja');

      final koKeys = _messageKeys(ko).toList();
      expect(koKeys, ['boardPreviewBuy', 'roomReqErrRange', 'shellBootErrorTitle']);
      expect(_messageKeys(en), _messageKeys(ko));
      expect(_messageKeys(ja), _messageKeys(ko));

      expect(en['shellBootErrorTitle'], "Couldn''t start");
      expect(ja['boardPreviewBuy'], 'Buying {amount} at {fee}');

      final rangeMeta = ko['@roomReqErrRange'] as Map<String, dynamic>;
      expect(rangeMeta['description'], '거래방');
      final rangePlaceholders = rangeMeta['placeholders'] as Map<String, dynamic>;
      expect(rangePlaceholders.keys.toList(), ['min', 'max']);
      expect(rangePlaceholders['min'], {'type': 'int'});
      expect(rangePlaceholders['max'], {'type': 'int'});

      final previewMeta = ko['@boardPreviewBuy'] as Map<String, dynamic>;
      final previewPlaceholders = previewMeta['placeholders'] as Map<String, dynamic>;
      expect(previewPlaceholders['amount'], {'type': 'String'});
      expect(previewPlaceholders['fee'], {'type': 'String'});
    });

    test(
      'rejects duplicate source keys, target collisions, empty text, placeholder mismatches, and unused overrides',
      () {
        expect(
          () => migrateTable(
            {
              'keys': [
                _entry(key: 'ui.ok', ko: '확인', en: 'OK', ja: 'OK'),
                _entry(key: 'ui.ok', ko: '확인', en: 'OK', ja: 'OK'),
              ],
            },
            overrides: const {},
            checkUnusedOverrides: false,
          ),
          throwsA(isA<MigrationError>().having((e) => e.message, 'message', contains('ui.ok'))),
        );

        expect(
          () => migrateTable(
            {
              'keys': [
                _entry(key: 'connect.err.self', ko: '가', en: 'a', ja: 'あ'),
                _entry(key: 'connect.errSelf', ko: '나', en: 'b', ja: 'い'),
              ],
            },
            overrides: const {},
            checkUnusedOverrides: false,
          ),
          throwsA(isA<MigrationError>().having((e) => e.message, 'message', contains('connectErrSelf'))),
        );

        expect(
          () => migrateTable(
            {
              'keys': [_entry(key: 'ui.ok', ko: '', en: 'OK', ja: 'OK')],
            },
            overrides: const {},
            checkUnusedOverrides: false,
          ),
          throwsA(isA<MigrationError>().having((e) => e.message, 'message', contains('ui.ok'))),
        );

        expect(
          () => migrateTable(
            {
              'keys': [_entry(key: 'ui.ok', ko: '확인', en: 'OK', ja: '')],
            },
            overrides: const {},
            checkUnusedOverrides: false,
          ),
          throwsA(isA<MigrationError>().having((e) => e.message, 'message', contains('ui.ok'))),
        );

        expect(
          () => migrateTable(
            {
              'keys': [
                _entry(
                  key: 'room.tooLong',
                  ko: '{max}자',
                  en: '{limit} chars',
                  ja: '{max}文字',
                  placeholders: const ['max'],
                ),
              ],
            },
            overrides: const {},
            checkUnusedOverrides: false,
          ),
          throwsA(isA<MigrationError>().having((e) => e.message, 'message', contains('room.tooLong'))),
        );

        expect(
          () => migrateTable(
            {
              'keys': [_entry(key: 'ui.ok', ko: '확인', en: 'OK', ja: 'OK')],
            },
            overrides: const {'_outside.unused': 'uiUnused'},
            checkUnusedOverrides: true,
          ),
          throwsA(isA<MigrationError>().having((e) => e.message, 'message', contains('_outside.unused'))),
        );
      },
    );
  });

  group('CLI determinism and committed ARB verification', () {
    test('running twice on the same input produces identical bytes', () {
      final work = _tempDir('i18n_migrate_twice_');
      final inputFile = File(p.join(work.path, 'table.json'))
        ..writeAsStringSync(
          jsonEncode({
            'keys': [
              _entry(
                key: 'shell.storageDamagedTitle',
                ko: '저장 데이터를 읽을 수 없어요',
                en: "Stored data can't be read",
                ja: '保存データを読み込めません',
              ),
              _entry(
                key: 'room.tooLong',
                ko: '메시지가 너무 길어요. {max}자까지 보낼 수 있어요.',
                en: 'Message too long. The limit is {max} characters.',
                ja: 'メッセージが長すぎます。{max}文字まで送信できます。',
                placeholders: const ['max'],
                screen: '거래방 / 取引ルーム',
              ),
            ],
          }),
        );

      final outA = p.join(work.path, 'run_a');
      final outB = p.join(work.path, 'run_b');
      final errA = StringBuffer();
      final errB = StringBuffer();

      expect(
        run(
          [inputFile.path, '--out-dir', outA],
          out: StringBuffer(),
          err: errA,
          overrides: const {},
          checkUnusedOverrides: false,
        ),
        0,
        reason: errA.toString(),
      );
      expect(
        run(
          [inputFile.path, '--out-dir', outB],
          out: StringBuffer(),
          err: errB,
          overrides: const {},
          checkUnusedOverrides: false,
        ),
        0,
        reason: errB.toString(),
      );

      for (final fileName in const ['app_ko.arb', 'app_en.arb', 'app_ja.arb']) {
        final bytesA = File(p.join(outA, fileName)).readAsBytesSync();
        final bytesB = File(p.join(outB, fileName)).readAsBytesSync();
        expect(bytesA, bytesB, reason: '$fileName differed between two runs');
      }
    });

    test('CLI returns exit code 1 on unsupported namespace and writes no files', () {
      final work = _tempDir('i18n_migrate_bad_ns_');
      final inputFile = File(p.join(work.path, 'bad.json'))
        ..writeAsStringSync(
          jsonEncode({
            'keys': [_entry(key: 'unknown.title', ko: '제목', en: 'Title', ja: 'タイトル')],
          }),
        );
      final outDir = p.join(work.path, 'out');
      final err = StringBuffer();

      final code = run(
        [inputFile.path, '--out-dir', outDir],
        out: StringBuffer(),
        err: err,
        overrides: const {},
        checkUnusedOverrides: false,
      );
      expect(code, 1);
      expect(err.toString(), contains('unknown'));
      expect(Directory(outDir).existsSync(), isFalse);
    });

    test('committed ARBs have matching message counts, key sets, sorted keys, and descriptions', () {
      final koText = File(p.join(defaultOutputDir, 'app_ko.arb')).readAsStringSync();
      final enText = File(p.join(defaultOutputDir, 'app_en.arb')).readAsStringSync();
      final jaText = File(p.join(defaultOutputDir, 'app_ja.arb')).readAsStringSync();

      expect(koText.endsWith('\n'), isTrue);
      expect(enText.endsWith('\n'), isTrue);
      expect(jaText.endsWith('\n'), isTrue);

      final ko = jsonDecode(koText) as Map<String, dynamic>;
      final en = jsonDecode(enText) as Map<String, dynamic>;
      final ja = jsonDecode(jaText) as Map<String, dynamic>;

      final koKeys = _messageKeys(ko);
      final enKeys = _messageKeys(en);
      final jaKeys = _messageKeys(ja);

      expect(enKeys.length, koKeys.length);
      expect(jaKeys.length, koKeys.length);
      expect(enKeys, koKeys);
      expect(jaKeys, koKeys);

      final orderedKo = koKeys.toList();
      final sortedKo = [...orderedKo]..sort();
      expect(orderedKo, sortedKo);

      for (final key in koKeys) {
        final meta = ko['@$key'];
        expect(meta, isA<Map<String, dynamic>>(), reason: 'missing @$key metadata');
        final description = (meta as Map<String, dynamic>)['description'];
        expect(description, isA<String>(), reason: 'missing description for @$key');
        expect((description as String).isNotEmpty, isTrue, reason: 'empty description for @$key');
      }
    });

    test('when i18n-table.json is present, migration reproduces committed ARBs byte-for-byte with 1:1 key mapping', () {
      final tableFile = File('i18n-table.json');
      if (!tableFile.existsSync()) return;

      final decoded = jsonDecode(tableFile.readAsStringSync()) as Map<String, dynamic>;
      final rawKeys = (decoded['keys'] as List<dynamic>).cast<Map<String, dynamic>>();
      final sourceKeys = [for (final row in rawKeys) row['key'] as String];
      final targetKeys = [for (final source in sourceKeys) toArbKey(source)];

      // Verify independent row count and 1:1 mapping from source keys to target ARB keys.
      expect(sourceKeys.toSet().length, rawKeys.length);
      expect(targetKeys.toSet().length, rawKeys.length);

      final work = _tempDir('i18n_migrate_real_');
      final outA = p.join(work.path, 'a');
      final outB = p.join(work.path, 'b');
      final errA = StringBuffer();
      final errB = StringBuffer();

      expect(
        run([tableFile.path, '--out-dir', outA], out: StringBuffer(), err: errA),
        0,
        reason: errA.toString(),
      );
      expect(
        run([tableFile.path, '--out-dir', outB], out: StringBuffer(), err: errB),
        0,
        reason: errB.toString(),
      );

      for (final fileName in const ['app_ko.arb', 'app_en.arb', 'app_ja.arb']) {
        final runABytes = File(p.join(outA, fileName)).readAsBytesSync();
        final runBBytes = File(p.join(outB, fileName)).readAsBytesSync();
        final committedBytes = File(p.join(defaultOutputDir, fileName)).readAsBytesSync();

        expect(runABytes, runBBytes, reason: '$fileName not deterministic across two runs');
        expect(runABytes, committedBytes, reason: '$fileName out of sync with committed ARB');

        final arbMap = jsonDecode(utf8.decode(committedBytes)) as Map<String, dynamic>;
        final msgKeys = _messageKeys(arbMap);
        expect(msgKeys.length, rawKeys.length, reason: '$fileName message count mismatch');
        expect(msgKeys, targetKeys.toSet(), reason: '$fileName key set mismatch');
      }
    });
  });
}
