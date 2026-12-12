import 'adapters/page_web.dart';
import 'build_kind.dart';
import 'composition_root.dart';
import 'run_with_crash_screen.dart';

void main() {
  const build = String.fromEnvironment('ILCHON_BUILD');
  final buildKind = BuildKind.parse(build);
  runWithCrashScreen(
    start: (showApp) =>
        build == 'dev' || build == 'test' ? runIlchon(buildKind, showApp: showApp) : runDeployIlchon(showApp: showApp),
    reload: reloadPage,
    logErrors: buildKind == BuildKind.dev,
  );
}
