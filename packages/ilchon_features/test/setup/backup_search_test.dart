import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:ilchon_features/ilchon_features.dart';
import 'package:ilchon_testkit/ilchon_testkit.dart';

import 'setup_harness.dart';

final class _Search implements BackupSearch, BackupFileSearch {
  final pending = <Completer<BackupOutcome>>[];
  final pendingFiles = <Completer<BackupOutcome>>[];
  String? lastFileText;

  @override
  Future<BackupOutcome> search(String words) {
    final c = Completer<BackupOutcome>();
    pending.add(c);
    return c.future;
  }

  @override
  Future<BackupOutcome> searchBackupFile(String words, String fileText) {
    lastFileText = fileText;
    final c = Completer<BackupOutcome>();
    pendingFiles.add(c);
    return c.future;
  }
}

Future<(SetupHarness, _Search, SetupRestoreViewModel)> _open() async {
  final h = await SetupHarness.open();
  final search = _Search();
  final flow = SetupFlow(
    entropy: SeededEntropy('setup'),
    derivation: h.derivation,
    lock: h.lock,
    clock: h.clock,
    backupSearch: search,
  );
  return (h, search, SetupRestoreViewModel(flow: flow, dispatch: h.dispatch));
}

void main() {
  group('restore with a backup search', () {
    test('accepted words show searching and wait for the result before the PIN', () async {
      final (h, search, model) = await _open();

      expect(model.submit(restoreWords()), isTrue);
      expect(model.backup, isA<BackupSearching>());
      expect(h.events, isEmpty);

      search.pending.single.complete(BackupOutcome.found);
      await pumpEventQueue();
      expect((model.backup! as BackupSearched).outcome, BackupOutcome.found);
      expect(h.events, isEmpty);

      model.continueToLock();
      expect((h.events.single as TapOpen).kind, LayerKind.setupLock);
    });

    test('unreachable relays can be checked again and then say nothing was found', () async {
      final (_, search, model) = await _open();
      model.submit(restoreWords());
      search.pending[0].complete(BackupOutcome.unreachable);
      await pumpEventQueue();
      expect((model.backup! as BackupSearched).outcome, BackupOutcome.unreachable);

      unawaited(model.searchBackup());
      expect(model.backup, isA<BackupSearching>());
      search.pending[1].complete(BackupOutcome.nothing);
      await pumpEventQueue();
      expect((model.backup! as BackupSearched).outcome, BackupOutcome.nothing);
    });

    for (final outcome in [BackupOutcome.newer, BackupOutcome.damaged]) {
      test('$outcome prevents installing an identity with an empty contact list', () async {
        final (h, search, model) = await _open();
        model.submit(restoreWords());
        search.pending.single.complete(outcome);
        await pumpEventQueue();
        expect((model.backup! as BackupSearched).outcome, outcome);

        model.continueToLock();
        expect(h.events, isEmpty);
        unawaited(model.searchBackup());
        search.pending.last.complete(BackupOutcome.found);
        await pumpEventQueue();
        model.continueToLock();
        expect((h.events.single as TapOpen).kind, LayerKind.setupLock);
      });
    }

    test('leaving while searching ignores the late result', () async {
      final (_, search, model) = await _open();
      model.submit(restoreWords());

      model.back();
      search.pending.single.complete(BackupOutcome.found);
      await pumpEventQueue();

      expect(model.backup, isA<BackupSearching>());
    });

    test('file restore transitions failed relay search into found or stays blocked on corrupt file', () async {
      final (h, search, model) = await _open();
      expect(model.supportsBackupFile, isTrue);
      model.submit(restoreWords());
      search.pending.single.complete(BackupOutcome.unreachable);
      await pumpEventQueue();
      expect((model.backup! as BackupSearched).outcome, BackupOutcome.unreachable);

      unawaited(model.searchBackupFile('bad-file'));
      expect(search.lastFileText, 'bad-file');
      search.pendingFiles.single.complete(BackupOutcome.damaged);
      await pumpEventQueue();
      expect((model.backup! as BackupSearched).outcome, BackupOutcome.damaged);
      model.continueToLock();
      expect(h.events, isEmpty);

      unawaited(model.searchBackupFile('good-file'));
      search.pendingFiles.last.complete(BackupOutcome.found);
      await pumpEventQueue();
      expect((model.backup! as BackupSearched).outcome, BackupOutcome.found);
      model.continueToLock();
      expect((h.events.single as TapOpen).kind, LayerKind.setupLock);
    });
  });
}
