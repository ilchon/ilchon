import 'package:flutter_test/flutter_test.dart';
import 'package:ilchon_core/ilchon_core.dart';
import 'package:ilchon_features/ilchon_features.dart';
import 'package:ilchon_testkit/ilchon_testkit.dart';

const _pin = '482915';
const _wrong = '135790';

Future<({VirtualClock clock, MemoryProfileVault vault, LockSession lock, UnlockViewModel model})> _locked() async {
  final clock = VirtualClock(const Instant(1767225600000));
  final vault = MemoryProfileVault(clock);
  final lock = await LockSession.open(
    vault: vault,
    clock: clock,
    page: () => (hidden: false, focused: true, blurCovers: false),
  );
  await lock.create(_pin, initial: const []);
  lock.lock();
  final model = UnlockViewModel(session: lock, clock: clock);
  addTearDown(model.dispose);
  return (clock: clock, vault: vault, lock: lock, model: model);
}

void main() {
  test('the right PIN opens the vault and keeps no PIN in the model', () async {
    final t = await _locked();

    final ok = await t.model.submit(_pin);

    expect(ok, isTrue);
    expect(t.lock.state, isA<Unlocked>());
    expect(t.model.problem, isNull);
    expect(t.model.blocked, isFalse);
  });

  test('a wrong PIN shows the notice and a later right PIN clears it', () async {
    final t = await _locked();

    expect(await t.model.submit(_wrong), isFalse);
    expect(t.model.problem, UnlockProblem.wrongPin);
    expect(t.model.waitLeft, isNull);

    expect(await t.model.submit(_pin), isTrue);
    expect(t.model.problem, isNull);
  });

  test('the fifth wrong PIN starts a wait that counts down and then lifts', () async {
    final t = await _locked();
    for (var i = 0; i < 5; i++) {
      await t.model.submit(_wrong);
    }

    expect(t.model.waitLeft, const Duration(seconds: 30));
    expect(t.model.blocked, isTrue);

    await t.clock.advance(const Duration(seconds: 10));
    expect(t.model.waitLeft, const Duration(seconds: 20));

    await t.clock.advance(const Duration(seconds: 20));
    expect(t.model.waitLeft, isNull);
    expect(t.model.blocked, isFalse);
  });

  test('during the wait a try does nothing, not even for the right PIN, and is not counted', () async {
    final t = await _locked();
    for (var i = 0; i < 5; i++) {
      await t.model.submit(_wrong);
    }
    final counted = t.vault.countedTries;
    final seen = t.vault.pinsSeen.length;

    final ok = await t.model.submit(_pin);

    expect(ok, isFalse);
    expect(t.vault.countedTries, counted);
    expect(t.vault.pinsSeen, hasLength(seen));
    expect(t.lock.state, isA<Locked>());
  });

  test('the right PIN works once the wait is over', () async {
    final t = await _locked();
    for (var i = 0; i < 5; i++) {
      await t.model.submit(_wrong);
    }
    await t.clock.advance(const Duration(seconds: 31));

    expect(await t.model.submit(_pin), isTrue);
  });

  test('a wait that was already running when the screen opened is shown at once', () async {
    final t = await _locked();
    for (var i = 0; i < 5; i++) {
      await t.model.submit(_wrong);
    }
    await t.clock.advance(const Duration(seconds: 5));

    final reopened = UnlockViewModel(session: t.lock, clock: t.clock);
    addTearDown(reopened.dispose);

    expect(reopened.waitLeft, const Duration(seconds: 25));
  });

  test('a vault failure shows the generic notice', () async {
    final t = await _locked();
    t.vault.failNext(VaultFailure.storageUnavailable);

    expect(await t.model.submit(_pin), isFalse);
    expect(t.model.problem, UnlockProblem.generic);
  });

  test('reset deletes the vault and leaves no vault to unlock', () async {
    final t = await _locked();

    final ok = await t.model.reset();

    expect(ok, isTrue);
    expect(t.lock.state, isA<NoVault>());
  });
}
