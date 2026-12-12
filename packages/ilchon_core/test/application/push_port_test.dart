@Tags(['web'])
library;

import 'package:ilchon_core/ilchon_core.dart';
import 'package:test/test.dart';

void main() {
  const token = PushToken(
    platform: PushPlatform.webPush,
    opaqueToken: 'private-token',
    endpoint: 'https://example.invalid/private-address',
  );

  test('tokens compare by value while redacting the credential and address', () {
    final same = PushToken(platform: token.platform, opaqueToken: token.opaqueToken, endpoint: token.endpoint);
    expect(token, same);
    expect(token.hashCode, same.hashCode);
    expect(token, isNot(const PushToken(platform: PushPlatform.webPush, opaqueToken: 'private-token')));
    expect(token.toString(), isNot(contains(token.opaqueToken)));
    expect(token.toString(), isNot(contains(token.endpoint!)));
  });

  test('the unsupported port cannot register, unregisters safely and emits nothing', () async {
    const port = UnsupportedPushPort();
    expect(port.support, PushSupport.unsupported);
    expect(await port.register(topicHash: 'opaque-hash'), const Err<PushToken?, PushFailure>(PushFailure.unsupported));
    expect(await port.unregister(token: token), const Ok<void, PushFailure>(null));
    expect(await port.wakeups.toList(), isEmpty);
  });
}
