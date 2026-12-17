import 'session_messaging.dart';

/// Text carried by the conformance bridge's JavaScript rejection.
({String message, String stack}) describeConformanceError(Object error, StackTrace stack) {
  // SessionMessagingFailure uses the default toString, so include its reason.
  final reason = error is SessionMessagingFailure ? ' (${error.failure.name})' : '';
  return (message: '${error.runtimeType}: $error$reason', stack: stack.toString());
}
