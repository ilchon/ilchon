import 'dart:async';

import 'package:ilchon_core/ilchon_core.dart';

Future<bool> launchWallet(
  String uri, {
  required Clock clock,
  required Stream<void> pageHidden,
  required void Function(String) navigate,
}) async {
  // Browsers do not report whether an external protocol handler opened.
  final result = Completer<bool>();
  final visibility = pageHidden.listen((_) {
    if (!result.isCompleted) result.complete(true);
  });
  final timeout = clock.after(const Duration(milliseconds: 1500), () {
    if (!result.isCompleted) result.complete(false);
  });
  try {
    navigate(uri);
    return await result.future;
  } catch (_) {
    return false;
  } finally {
    timeout.cancel();
    await visibility.cancel();
  }
}
