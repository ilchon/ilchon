import 'dart:typed_data';

/// An injected source of random bytes.
abstract interface class Entropy {
  /// 무작위 바이트를 정확히 [n]개 반환한다.
  Uint8List bytes(int n);
}
