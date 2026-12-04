import 'build_kind.dart';
import 'composition_root.dart';

void main() {
  runIlchon(BuildKind.parse(const String.fromEnvironment('ILCHON_BUILD')));
}
