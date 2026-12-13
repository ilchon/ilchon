/// A sender port whose parameter still names a transport detail.
abstract interface class Sender {
  /// Sends the body.
  void send(String body, {required String relayUrl});
}
