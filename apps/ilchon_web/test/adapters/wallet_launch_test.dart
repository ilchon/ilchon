import 'dart:async';

import 'package:ilchon_core/ilchon_core.dart';
import 'package:ilchon_testkit/ilchon_testkit.dart';
import 'package:ilchon_web/adapters/wallet_launch.dart';
import 'package:test/test.dart';

void main() {
  late VirtualClock clock;
  late StreamController<void> pageHidden;

  setUp(() {
    clock = VirtualClock(const Instant(0));
    pageHidden = StreamController<void>.broadcast(sync: true);
    addTearDown(pageHidden.close);
  });

  test('a page hide within the wait reports a wallet handoff', () async {
    const uri = 'lightning:invoice';
    final navigations = <String>[];
    final outcome = launchWallet(uri, clock: clock, pageHidden: pageHidden.stream, navigate: navigations.add);
    expect(navigations, [uri]);

    await clock.advance(const Duration(seconds: 1));
    pageHidden.add(null);
    expect(await outcome, isTrue);
    await clock.advance(const Duration(seconds: 2));
  });

  test('a page that stays visible reports failure after the wait', () async {
    final outcome = launchWallet('bitcoin:address', clock: clock, pageHidden: pageHidden.stream, navigate: (_) {});
    bool? opened;
    unawaited(outcome.then((value) => opened = value));

    await clock.advance(const Duration(seconds: 1));
    expect(opened, isNull);
    await clock.advance(const Duration(seconds: 1));
    expect(opened, isFalse);
  });

  test('a browser navigation error reports failure without waiting', () async {
    final outcome = launchWallet(
      'bitcoin:address',
      clock: clock,
      pageHidden: pageHidden.stream,
      navigate: (_) => throw StateError('navigation blocked'),
    );
    expect(await outcome, isFalse);
  });
}
