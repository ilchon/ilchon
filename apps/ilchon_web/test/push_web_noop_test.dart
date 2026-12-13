import 'package:ilchon_core/ilchon_core.dart';
import 'package:ilchon_web/adapters/push_web_noop.dart';
import 'package:test/test.dart';

void main() {
  const token = PushToken(
    platform: PushPlatform.webPush,
    opaqueToken: 'opaque-token',
    endpoint: 'https://example.invalid/push',
  );

  test('UnsupportedPushWeb reports unsupported push and emits no wakeups', () async {
    const push = UnsupportedPushWeb();

    expect(const UnsupportedPushWeb().support, PushSupport.unsupported);
    expect(await push.register(topicHash: 'opaque-topic'), const Err<PushToken?, PushFailure>(PushFailure.unsupported));
    expect(await push.unregister(token: token), const Ok<void, PushFailure>(null));
    expect(await push.wakeups.isEmpty, isTrue);
  });
}
