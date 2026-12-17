import 'package:ilchon_core/ilchon_core.dart';
import 'package:test/test.dart';

import 'real_core_test.dart' show Rig, wordsA, wordsB;

void main() {
  late Rig r;
  setUp(() => r = Rig());
  tearDown(() => r.close());

  const cases = {
    NetFailure.inviteExpired: ConnectFailure.expired,
    NetFailure.peerInviteRefInvalid: ConnectFailure.expired,
    NetFailure.peerInviteRefNotFound: ConnectFailure.network,
    NetFailure.offline: ConnectFailure.network,
    NetFailure.inviteNotDelivered: ConnectFailure.network,
    NetFailure.storageUnavailable: ConnectFailure.network,
  };
  for (final MapEntry(key: failure, value: reason) in cases.entries) {
    test('CONN-ERR ${failure.name} shows ${reason.name} after a valid scan', () async {
      final a = await r.make(wordsA);
      final b = await r.make(wordsB);
      final scanner = a.me.current!.pubkey.hex.compareTo(b.me.current!.pubkey.hex) < 0 ? a : b;
      final peer = identical(scanner, a) ? b : a;
      await scanner.startConnect();
      await peer.startConnect();
      r.relay.endpoint(scanner.me.current!.pubkey).openFailure = failure;

      await scanner.submitScan((peer.connect.current as ConnectShowing).payload);

      expect(scanner.connect.current, isA<ConnectFailed>().having((view) => view.reason, 'reason', reason));
      expect(scanner.contacts.current, isEmpty);
    });
  }
}
