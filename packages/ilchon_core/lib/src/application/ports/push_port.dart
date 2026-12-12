import 'result.dart';

/// Whether the runtime can register for push notifications.
enum PushSupport {
  /// Registration is available.
  supported,

  /// The app must be installed before registration.
  requiresInstall,

  /// The runtime has no push integration.
  unsupported,
}

/// The provider used to route a notification.
enum PushPlatform {
  /// Web Push.
  webPush,

  /// Apple Push Notification service.
  apns,

  /// Firebase Cloud Messaging.
  fcm,

  /// UnifiedPush.
  unifiedPush,
}

/// Why a push operation failed.
enum PushFailure {
  /// Push is unsupported.
  unsupported,

  /// The user or runtime denied permission.
  permissionDenied,

  /// A network request failed.
  networkError,

  /// The push service is unavailable.
  unavailable,

  /// The token failed validation.
  invalidToken,
}

/// An opaque registration with a push provider.
final class PushToken {
  /// Creates a provider token with an optional delivery endpoint.
  const PushToken({required this.platform, required this.opaqueToken, this.endpoint});

  /// The delivery provider.
  final PushPlatform platform;

  /// The provider-issued credential.
  final String opaqueToken;

  /// The provider's delivery address, when supplied.
  final String? endpoint;

  @override
  bool operator ==(Object other) =>
      other is PushToken &&
      platform == other.platform &&
      opaqueToken == other.opaqueToken &&
      endpoint == other.endpoint;

  @override
  int get hashCode => Object.hash(platform, opaqueToken, endpoint);

  @override
  String toString() => 'PushToken($platform, opaqueToken: [redacted], endpoint: [redacted])';
}

/// Registers opaque topic hashes and receives content-free wakeups.
abstract interface class PushPort {
  /// Whether this runtime can register.
  PushSupport get support;

  /// Registers for [topicHash] and returns the provider token, when supplied.
  Future<Result<PushToken?, PushFailure>> register({required String topicHash});

  /// Removes a provider registration.
  Future<Result<void, PushFailure>> unregister({required PushToken token});

  /// Wakeups identified only by their opaque topic hash.
  Stream<String> get wakeups;
}

/// The default for runtimes without push integration.
final class UnsupportedPushPort implements PushPort {
  /// Creates an inert push port.
  const UnsupportedPushPort();

  @override
  PushSupport get support => PushSupport.unsupported;

  @override
  Future<Result<PushToken?, PushFailure>> register({required String topicHash}) async =>
      const Err(PushFailure.unsupported);

  @override
  Future<Result<void, PushFailure>> unregister({required PushToken token}) async => const Ok(null);

  @override
  Stream<String> get wakeups => const Stream<String>.empty();
}
