import 'dart:math';
import 'dart:typed_data';

import 'package:ilchon_core/ilchon_core.dart';

/// [Entropy] from the browser's secure random source (`crypto.getRandomValues`).
final class WebEntropy implements Entropy {
  WebEntropy() : _random = Random.secure();

  final Random _random;

  @override
  Uint8List bytes(int n) => Uint8List.fromList(List.generate(n, (_) => _random.nextInt(256)));
}
