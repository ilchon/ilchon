import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:ilchon_core/ilchon_core.dart';
import 'package:ilchon_testkit/ilchon_testkit.dart';
import 'package:test/test.dart';

const _pin = '482915';
const _otherPin = '135790';

Future<
  ({
    LockSession lock,
    MemoryProfileVault vault,
    VirtualClock clock,
    ({bool hidden, bool focused, bool blurCovers}) Function() page,
    void Function(bool hidden) setHidden,
  })
>
_open({Duration lockAfter = const Duration(minutes: 5)}) async {
  final clock = VirtualClock(const Instant(1000000));
  final vault = MemoryProfileVault(clock);
  var hidden = false;
  final lock = await LockSession.open(
    vault: vault,
    clock: clock,
    page: () => (hidden: hidden, focused: !hidden, blurCovers: false),
    lockAfter: lockAfter,
  );
  return (
    lock: lock,
    vault: vault,
    clock: clock,
    page: () => (hidden: hidden, focused: !hidden, blurCovers: false),
    setHidden: (bool v) => hidden = v,
  );
}

void main() {
  for (final replaced in [true, false, null]) {
    test('open checks the replacement marker before accepting a PIN ($replaced)', () async {
      final clock = VirtualClock(const Instant(1000000));
      final vault = MemoryProfileVault(clock);
      final session = await vault.create(
        _pin,
        initial: [if (replaced != null) Put('meta:replaced', utf8.encode(jsonEncode(replaced)))],
      );
      session.close();

      final opening = LockSession.open(
        vault: vault,
        clock: clock,
        page: () => (hidden: false, focused: true, blurCovers: false),
      );
      if (replaced == true) {
        await expectLater(
          opening,
          throwsA(isA<VaultException>().having((e) => e.failure.code, 'failure code', 'replaced')),
        );
        expect(vault.pinsSeen, [_pin]);
      } else {
        final lock = await opening;
        addTearDown(lock.dispose);
        expect(lock.state, isA<Locked>());
        expect(await lock.unlock(_pin), const Ok<void, LockFailure>(null));
      }
    });
  }

  test('a fresh profile has no vault and create opens it with the initial values', () async {
    final t = await _open();
    expect(t.lock.state, isA<NoVault>());

    final result = await t.lock.create(
      _pin,
      initial: [
        Put('a', Uint8List.fromList([1])),
      ],
    );

    expect(result, isA<Ok<void, LockFailure>>());
    final state = t.lock.state;
    expect(state, isA<Unlocked>());
    expect(await (state as Unlocked).session.kv.get('a'), [1]);
  });

  test('a weak PIN is refused before the vault is asked', () async {
    final t = await _open();

    final result = await t.lock.create('111111', initial: const []);

    expect(result, const Err<void, LockFailure>(LockFailure.weakPin));
    expect(t.lock.state, isA<NoVault>());
    expect(t.vault.pinsSeen, isEmpty);
  });

  test('wrong PINs wait from the fifth and the wait refuses even the right PIN', () async {
    final t = await _open();
    await t.lock.create(_pin, initial: const []);
    t.lock.lock();
    expect(t.lock.state, isA<Locked>());

    for (var i = 0; i < 4; i++) {
      expect(await t.lock.unlock(_otherPin), const Err<void, LockFailure>(LockFailure.wrongPin));
      expect((t.lock.state as Locked).waitUntil, isNull);
    }
    expect(await t.lock.unlock(_otherPin), const Err<void, LockFailure>(LockFailure.wrongPin));
    final now = t.clock.now().epochMs;
    expect((t.lock.state as Locked).waitUntil?.epochMs, now + 30000);

    final tries = t.vault.countedTries;
    expect(await t.lock.unlock(_pin), const Err<void, LockFailure>(LockFailure.pinWait));
    expect(t.vault.countedTries, tries, reason: 'a refused try is not counted and derives nothing');

    await t.clock.advance(const Duration(seconds: 30));
    expect(await t.lock.unlock(_pin), isA<Ok<void, LockFailure>>());
    expect(t.lock.state, isA<Unlocked>());
  });

  test('a wait set before a reload is read from the vault at open', () async {
    final t = await _open();
    await t.lock.create(_pin, initial: const []);
    t.lock.lock();
    for (var i = 0; i < 5; i++) {
      await t.lock.unlock(_otherPin);
    }

    final reopened = await LockSession.open(vault: t.vault, clock: t.clock, page: t.page);

    expect((reopened.state as Locked).waitUntil?.epochMs, t.clock.now().epochMs + 30000);
  });

  test('a page hidden longer than the auto-lock time locks and closes the store', () async {
    final t = await _open(lockAfter: const Duration(minutes: 1));
    await t.lock.create(_pin, initial: const []);
    final session = (t.lock.state as Unlocked).session;

    t.setHidden(true);
    t.lock.pageEvent(const RelockHide());
    expect(t.lock.covered, isTrue);
    expect(t.lock.state, isA<Unlocked>());

    await t.clock.advance(const Duration(minutes: 1));

    expect(t.lock.state, isA<Locked>());
    await expectLater(
      session.kv.get('a'),
      throwsA(isA<StorageException>().having((e) => e.failure, 'failure', StorageFailure.locked)),
    );
  });

  test('coming back before the auto-lock time stays unlocked and uncovers', () async {
    final t = await _open(lockAfter: const Duration(minutes: 1));
    await t.lock.create(_pin, initial: const []);

    t.setHidden(true);
    t.lock.pageEvent(const RelockHide());
    await t.clock.advance(const Duration(seconds: 30));
    t.setHidden(false);
    t.lock.pageEvent(const RelockShow());
    await t.clock.advance(const Duration(minutes: 2));

    expect(t.lock.state, isA<Unlocked>());
    expect(t.lock.covered, isFalse);
  });

  for (final beforeUnlock in [const Duration(seconds: 30), const Duration(minutes: 1)]) {
    test('hiding during PIN handling counts before unlock finishes ($beforeUnlock)', () async {
      const delay = Duration(minutes: 1);
      final t = await _open();
      (await t.vault.create(_pin, initial: const [])).close();
      final vault = _DelayedUnlock(t.vault);
      final lock = await LockSession.open(vault: vault, clock: t.clock, page: t.page, lockAfter: delay);
      addTearDown(lock.dispose);
      final opening = lock.unlock(_pin);
      t.setHidden(true);
      lock.pageEvent(const RelockHide());
      await t.clock.advance(beforeUnlock);
      vault.resume.complete();

      if (beforeUnlock < delay) {
        expect(await opening, isA<Ok<void, LockFailure>>());
        expect(lock.covered, isTrue);
        await t.clock.advance(delay - beforeUnlock);
      } else {
        expect(await opening, isA<Err<void, LockFailure>>());
      }
      expect(lock.state, isA<Locked>());
    });
  }

  test('show uses the original relock delay if the hidden timer has not had a chance to fire', () async {
    final t = await _open();
    await t.lock.create(_pin, initial: const []);
    t.setHidden(true);
    t.lock.pageEvent(const RelockHide());
    t.lock.lockAfter = const Duration(minutes: 15);

    t.clock.setWallClock(Instant(t.clock.now().epochMs + const Duration(minutes: 5).inMilliseconds));
    t.setHidden(false);
    t.lock.pageEvent(const RelockShow());

    expect(t.lock.state, isA<Locked>());
  });

  test('coverChanges reports each change of covered and a lock ends the cover', () async {
    final t = await _open(lockAfter: const Duration(minutes: 1));
    await t.lock.create(_pin, initial: const []);
    final seen = <bool>[];
    t.lock.coverChanges.listen(seen.add);

    t.setHidden(true);
    t.lock.pageEvent(const RelockHide());
    t.lock.pageEvent(const RelockHide());
    expect(seen, [true]);

    await t.clock.advance(const Duration(minutes: 1));
    expect(t.lock.state, isA<Locked>());
    expect(seen, [true, false]);
  });

  test('wipe from the unlocked state returns to no vault and a new vault can be made', () async {
    final t = await _open();
    await t.lock.create(
      _pin,
      initial: [
        Put('a', Uint8List.fromList([1])),
      ],
    );
    final session = (t.lock.state as Unlocked).session;

    expect(await t.lock.wipe(), isA<Ok<void, LockFailure>>());

    expect(t.lock.state, isA<NoVault>());
    expect(await t.vault.status(), isNull);
    expect(await t.vault.kv.keys(), isEmpty);
    await expectLater(session.kv.get('a'), throwsA(isA<StorageException>()));
    expect(await t.lock.create(_otherPin, initial: const []), isA<Ok<void, LockFailure>>());
  });

  test('wipe also works while locked', () async {
    final t = await _open();
    await t.lock.create(_pin, initial: const []);
    t.lock.lock();

    await t.lock.wipe();

    expect(t.lock.state, isA<NoVault>());
  });

  test('calls that do not fit the state are refused', () async {
    final t = await _open();
    expect(await t.lock.unlock(_pin), const Err<void, LockFailure>(LockFailure.wrongState));
    await t.lock.create(_pin, initial: const []);
    expect(await t.lock.create(_otherPin, initial: const []), const Err<void, LockFailure>(LockFailure.wrongState));
    expect(await t.lock.unlock(_pin), const Err<void, LockFailure>(LockFailure.wrongState));
  });

  test('a storage failure on create keeps the state and reports storage', () async {
    final t = await _open();
    t.vault.failNext(VaultFailure.storageQuota);

    expect(await t.lock.create(_pin, initial: const []), const Err<void, LockFailure>(LockFailure.storage));
    expect(t.lock.state, isA<NoVault>());
  });

  test('every state change is announced in order', () async {
    final t = await _open();
    final seen = <Type>[];
    t.lock.changes.listen((s) => seen.add(s.runtimeType));

    await t.lock.create(_pin, initial: const []);
    t.lock.lock();
    await t.lock.unlock(_pin);
    await t.lock.wipe();

    expect(seen, [Unlocked, Locked, Unlocked, NoVault]);
  });
}

final class _DelayedUnlock implements ProfileVault {
  _DelayedUnlock(this._inner);

  final ProfileVault _inner;
  final resume = Completer<void>();

  @override
  Future<VaultSession> unlock(String pin) async {
    await resume.future;
    return _inner.unlock(pin);
  }

  @override
  Future<VaultStatus?> status() => _inner.status();

  @override
  Future<VaultSession> create(String pin, {required List<KvOp> initial}) => _inner.create(pin, initial: initial);

  @override
  Future<void> wipe() => _inner.wipe();
}
