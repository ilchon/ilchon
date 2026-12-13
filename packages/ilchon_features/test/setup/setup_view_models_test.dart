import 'package:flutter_test/flutter_test.dart';
import 'package:ilchon_core/ilchon_core.dart';
import 'package:ilchon_features/ilchon_features.dart';

import 'setup_harness.dart';

Future<LockState> _stateAfter(SetupHarness h) async {
  await h.clock.pump();
  return h.lock.state;
}

void main() {
  group('StartViewModel', () {
    test('each choice opens its own screen', () async {
      final h = await SetupHarness.open();
      final model = StartViewModel(flow: h.flow, dispatch: h.dispatch);

      model.chooseNew();
      model.chooseRestore();

      expect(h.events.map((e) => (e as TapOpen).kind), [LayerKind.setupWords, LayerKind.setupRestore]);
    });

    test('arriving drops words held from an earlier try', () async {
      final h = await SetupHarness.open();
      h.flow.draftNewWords();

      StartViewModel(flow: h.flow, dispatch: h.dispatch);

      expect(h.flow.hasWords, isFalse);
    });
  });

  group('SetupWordsViewModel', () {
    Future<(SetupHarness, SetupWordsViewModel, List<String>)> open({bool copyWorks = true}) async {
      final h = await SetupHarness.open();
      final copied = <String>[];
      final model = SetupWordsViewModel(
        flow: h.flow,
        dispatch: h.dispatch,
        copy: (text) async {
          copied.add(text);
          return copyWorks;
        },
      );
      return (h, model, copied);
    }

    test('shows 12 listed words that make a valid key phrase', () async {
      final (_, model, _) = await open();

      expect(model.words, hasLength(12));
      expect(validate(model.words.join(' ')), isTrue);
    });

    test('next without the tick shows the red line and stays', () async {
      final (h, model, _) = await open();

      model.next();

      expect(model.checkRequired, isTrue);
      expect(h.events, isEmpty);
    });

    test('ticking clears the red line and next opens the lock screen', () async {
      final (h, model, _) = await open();
      model.next();

      model.setAcknowledged(true);
      model.next();

      expect(model.checkRequired, isFalse);
      expect((h.events.single as TapOpen).kind, LayerKind.setupLock);
    });

    test('copy puts the 12 words on the clipboard and reports it once', () async {
      final (_, model, copied) = await open();

      await model.copy();

      expect(copied.single, model.words.join(' '));
      expect(model.takeCopyOutcome(), CopyOutcome.copied);
      expect(model.takeCopyOutcome(), isNull);
    });

    test('a clipboard that refuses is reported as failed', () async {
      final (_, model, _) = await open(copyWorks: false);

      await model.copy();

      expect(model.takeCopyOutcome(), CopyOutcome.failed);
    });

    test('back forgets the words and closes the screen', () async {
      final (h, model, _) = await open();

      model.back();

      expect(h.flow.hasWords, isFalse);
      expect((h.events.single as Close).kind, LayerKind.setupWords);
    });
  });

  group('SetupRestoreViewModel', () {
    test('words typed so far are counted and unlisted ones are marked by place', () async {
      final h = await SetupHarness.open();
      final model = SetupRestoreViewModel(flow: h.flow, dispatch: h.dispatch);

      model.edited('leader monkey parot');

      expect(model.count, 3);
      expect((model.problem! as UnknownWords).places, [3]);
    });

    test('fewer than 12 listed words is a count problem and goes nowhere', () async {
      final h = await SetupHarness.open();
      final model = SetupRestoreViewModel(flow: h.flow, dispatch: h.dispatch);

      final went = model.submit('leader monkey parrot');

      expect(went, isFalse);
      expect((model.problem! as WrongCount).count, 3);
      expect(h.events, isEmpty);
      expect(h.flow.hasWords, isFalse);
    });

    test('12 listed words with a wrong checksum are refused', () async {
      final h = await SetupHarness.open();
      final model = SetupRestoreViewModel(flow: h.flow, dispatch: h.dispatch);
      final words = List.filled(12, 'abandon').join(' ');

      final went = model.submit(words);

      expect(went, isFalse);
      expect(model.problem, isA<BadChecksum>());
      expect(h.flow.hasWords, isFalse);
    });

    test('12 right words are held for the lock screen, however they were typed', () async {
      final h = await SetupHarness.open();
      final model = SetupRestoreViewModel(flow: h.flow, dispatch: h.dispatch);
      final words = restoreWords();

      final went = model.submit('  ${words.toUpperCase().replaceAll(' ', '\n')} ');

      expect(went, isTrue);
      expect(model.problem, isNull);
      expect(h.flow.draftNewWords().join(' '), words);
      expect((h.events.single as TapOpen).kind, LayerKind.setupLock);
    });

    test('back forgets the words', () async {
      final h = await SetupHarness.open();
      final model = SetupRestoreViewModel(flow: h.flow, dispatch: h.dispatch);
      model.submit(restoreWords());

      model.back();

      expect(h.flow.hasWords, isFalse);
      expect((h.events.last as Close).kind, LayerKind.setupRestore);
    });
  });

  group('SetupLockViewModel', () {
    Future<(SetupHarness, SetupLockViewModel)> open({String? restored}) async {
      final h = await SetupHarness.open();
      if (restored == null) {
        h.flow.draftNewWords();
      } else {
        h.flow.adopt(restored);
      }
      return (h, SetupLockViewModel(flow: h.flow, dispatch: h.dispatch));
    }

    test('two PINs that differ are refused before anything is made', () async {
      final (h, model) = await open();

      final ok = await model.submit(goodPin, otherPin);

      expect(ok, isFalse);
      expect(model.problem, SetupLockProblem.mismatch);
      expect(h.vault.pinsSeen, isEmpty);
      expect(h.derivation.wordsSeen, isEmpty);
    });

    test('a weak PIN is refused with its own message', () async {
      final (h, model) = await open();

      final ok = await model.submit('111111', '111111');

      expect(ok, isFalse);
      expect(model.problem, SetupLockProblem.weakPin);
      expect(h.vault.pinsSeen, isEmpty);
    });

    test('a good PIN writes the vault with the identity record, opens it and finishes setup', () async {
      final (h, model) = await open();
      final words = h.flow.draftNewWords().join(' ');

      final ok = await model.submit(goodPin, goodPin);

      expect(ok, isTrue);
      expect(h.events.single, isA<SetupDone>());
      expect(model.busy, isFalse);
      expect(model.problem, isNull);
      final state = await _stateAfter(h);
      final bytes = await (state as Unlocked).session.kv.get(StoredKey.idRecord.pattern);
      final record = decodeRecord(StoredKey.idRecord.pattern, bytes!) as Map<String, Object?>;
      expect(record['words'], words);
      expect(record['createdAtS'], 1767225600);
      expect(record['pubkey'], matches(RegExp(r'^[0-9a-f]{64}$')));
      expect(h.flow.hasWords, isFalse);
    });

    test('restored words become the stored identity', () async {
      final words = restoreWords();
      final (h, model) = await open(restored: words);

      await model.submit(goodPin, goodPin);

      final state = await _stateAfter(h);
      final bytes = await (state as Unlocked).session.kv.get(StoredKey.idRecord.pattern);
      final record = decodeRecord(StoredKey.idRecord.pattern, bytes!) as Map<String, Object?>;
      expect(record['words'], words);
    });

    test('a storage failure keeps the words so that the person can try again', () async {
      final (h, model) = await open();
      h.vault.failNext(VaultFailure.storageUnavailable);

      final first = await model.submit(goodPin, goodPin);
      final second = await model.submit(goodPin, goodPin);

      expect(first, isFalse);
      expect(model.problem, isNull, reason: 'the second try cleared the notice');
      expect(second, isTrue);
      expect(h.events.whereType<SetupDone>(), hasLength(1));
    });

    test('a failed key derivation shows the generic notice and finishes nothing', () async {
      final (h, model) = await open();
      h.derivation.failNext(IdentityFailure.cryptoFailed);

      final ok = await model.submit(goodPin, goodPin);

      expect(ok, isFalse);
      expect(model.problem, SetupLockProblem.generic);
      expect(h.events, isEmpty);
      expect(h.lock.state, isA<NoVault>());
    });

    test('a vault made in another tab is reported as such', () async {
      final (h, model) = await open();
      await h.vault.create(goodPin, initial: const []);

      final ok = await model.submit(goodPin, goodPin);

      expect(ok, isFalse);
      expect(model.problem, SetupLockProblem.vaultExists);
    });

    test('no words held is a generic failure, not a crash', () async {
      final h = await SetupHarness.open();
      final model = SetupLockViewModel(flow: h.flow, dispatch: h.dispatch);

      expect(await model.submit(goodPin, goodPin), isFalse);
      expect(model.problem, SetupLockProblem.generic);
    });

    test('back forgets the words and closes the screen', () async {
      final (h, model) = await open();

      model.back();

      expect(h.flow.hasWords, isFalse);
      expect((h.events.single as Close).kind, LayerKind.setupLock);
    });
  });
}
