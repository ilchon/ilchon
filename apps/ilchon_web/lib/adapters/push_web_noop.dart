import 'package:ilchon_core/ilchon_core.dart';

/// Browser fallback reporting that push notifications are unsupported on web.
final class UnsupportedPushWeb implements PushPort {
  /// Creates the inert web push adapter.
  const UnsupportedPushWeb();

  static const _delegate = UnsupportedPushPort();

  @override
  PushSupport get support => _delegate.support;

  @override
  Future<Result<PushToken?, PushFailure>> register({required String topicHash}) =>
      _delegate.register(topicHash: topicHash);

  @override
  Future<Result<void, PushFailure>> unregister({required PushToken token}) => _delegate.unregister(token: token);

  @override
  Stream<String> get wakeups => _delegate.wakeups;
}
