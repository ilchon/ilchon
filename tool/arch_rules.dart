/// The dependency rules of the Dart workspace, as data. `check_arch.dart` enforces them.
///
/// A workspace member that has no row in [packageRules] is itself a violation, so adding a package
/// means adding its row here and nowhere else.
library;

/// What one workspace member may depend on and import.
class PackageRule {
  const PackageRule({
    required this.dependencies,
    this.devDependencies = const {},
    this.pure = false,
    this.flutter = false,
  });

  /// Names allowed under `dependencies` and importable from `lib/`. Workspace members and outside packages alike.
  final Set<String> dependencies;

  /// Names also allowed under `dev_dependencies` and importable from everything but `lib/`.
  final Set<String> devDependencies;

  /// Pure Dart: none of [forbiddenInPure], no Flutter SDK dependency.
  final bool pure;

  /// May depend on the Flutter SDK.
  final bool flutter;
}

/// Key `ilchon_workspace` is the root package: it owns `tool/`.
const Map<String, PackageRule> packageRules = {
  'ilchon_workspace': PackageRule(
    dependencies: {},
    devDependencies: {'analyzer', 'crypto', 'lints', 'path', 'test', 'yaml'},
  ),
  'ilchon_core': PackageRule(
    dependencies: {'meta', 'collection', 'blockchain_utils', 'crypto', 'unorm_dart'},
    devDependencies: {'ilchon_testkit', 'test'},
    pure: true,
  ),
  'ilchon_testkit': PackageRule(dependencies: {'ilchon_core', 'meta'}, devDependencies: {'test'}, pure: true),
  'ilchon_marmot_host': PackageRule(
    dependencies: {'ilchon_core', 'meta', 'collection'},
    devDependencies: {'ilchon_testkit', 'test', 'lints'},
  ),
  'ilchon_mdk_web': PackageRule(
    dependencies: {'ilchon_marmot_host', 'web', 'web_socket_channel'},
    devDependencies: {'ilchon_core', 'ilchon_testkit', 'stream_channel', 'test'},
  ),
  'ilchon_design': PackageRule(
    dependencies: {'flutter', 'material_ui'},
    devDependencies: {'flutter_test'},
    flutter: true,
  ),
  'ilchon_features': PackageRule(
    dependencies: {'flutter', 'flutter_localizations', 'ilchon_design', 'ilchon_core', 'provider', 'intl'},
    devDependencies: {'ilchon_testkit', 'flutter_test'},
    flutter: true,
  ),
  'ilchon_web': PackageRule(
    dependencies: {'flutter', 'ilchon_features', 'ilchon_core', 'ilchon_marmot_host', 'ilchon_mdk_web', 'http', 'web'},
    devDependencies: {'flutter_test', 'ilchon_testkit', 'stream_channel', 'test'},
    flutter: true,
  ),
};

/// Packages whose library code must use design tokens for visual values.
const designTokenPackages = {'ilchon_design', 'ilchon_features'};
const generatedDesignTokens = 'tokens.g.dart';

/// Vendored Coconut UI folder under `packages/ilchon_design/lib/src/` exempt from `rule h` only.
const vendoredDesignFolder = 'coconut';

/// Platform libraries forbidden inside `packages/ilchon_design/lib/`.
const Set<String> forbiddenInDesign = {'dart:io', 'dart:ffi', 'dart:isolate'};

/// Libraries pure packages may not import, directly or through a re-export (matched by prefix).
const Set<String> forbiddenInPure = {
  'dart:io',
  'dart:html',
  'dart:js',
  'dart:js_interop',
  'dart:js_interop_unsafe',
  'dart:js_util',
  'dart:ffi',
  'dart:isolate',
  'dart:mirrors',
  'dart:ui',
  'dart:web_audio',
  'dart:web_gl',
  'dart:web_sql',
  'dart:indexed_db',
  'dart:svg',
  'package:web',
  'package:flutter',
  'package:flutter_test',
  'package:http',
};

/// Source layers of `ilchon_core/lib/src/`. Any other folder or loose file there is a violation.
const Set<String> coreLayers = {'domain', 'application'};

/// Which other zones of `domain/` a zone may see, through `<zone>/<zone>.dart` only.
/// Every zone may also use `shared` and `wire` freely.
const Map<String, Set<String>> zoneMap = {
  'relationship': {},
  'channel': {'relationship'},
  'matching': {'relationship', 'channel'},
  'trade': {'relationship', 'channel', 'matching'},
  'recovery': {'relationship', 'channel'},
  'payments': {},
  'lnaddress': {'payments'},
  'identity': {},
  'protection': {},
  'preferences': {},
  'support_log': {},
  'offer': {},
  'rates': {},
  'shared': {},
  'wire': {},
};

/// Names that no Dart file of the apps and packages may use, matched in the token stream
/// (so comments never match; a string matches by its whole content).

/// Event names a page unload handler is registered under, compared in lower case.
const Set<String> bannedEventNames = {'unload', 'beforeunload'};

/// Identifiers that register an unload handler through a property, compared in lower case without `_`.
const Set<String> bannedHandlerNames = {'onunload', 'onbeforeunload', 'beforeunload'};

/// Word sequences that may not appear in any identifier, split at capitals and underscores, compared in lower case.
const List<List<String>> bannedIdentifierWords = [
  ['verified', 'match'],
  ['offer', 'disclosure'],
];

/// `<Type>.<member>` pairs that may not be called.
const Set<String> bannedMemberUses = {'Clipboard.getData'};

/// Shapes of tracking numbers that a comment may not cite, as regular expressions over the comment text.
const List<String> internalIdPatterns = [
  r'결정 ?\d+',
  r'\b[Dd]ecision #?\d+',
  r'\bOD-\d+\b',
  r'\bO-\d+\b',
  r'\bV-[A-Z]+(?:-[A-Z0-9]+)+\b',
];

/// A decision number written into a Dart file name, such as `offer_sharing_d299_test.dart`.
const String internalIdInFileName = r'(?:^|_)d\d+(?=[_.])';

/// Zones every zone may use without a row in [zoneMap].
const Set<String> openZones = {'shared', 'wire'};

/// The only Dart files directly under `ilchon_core/lib/`.
const Set<String> coreEntryPoints = {'ilchon_core.dart', 'testing.dart'};

/// Declarations whose use is forbidden, as `<library>::<Name>` or `<library>::<Type>.<member>`.
/// `Random` and `Timer` are matched by type, so every constructor and member counts.
const Set<String> forbiddenInDomain = {
  'dart:core::DateTime.now',
  'dart:core::DateTime.timestamp',
  'dart:core::Stopwatch',
  'dart:core::print',
  'dart:math::Random',
  'dart:async::Timer',
  'dart:async::Future.delayed',
  'dart:async::StreamController',
};

/// Same, for `application/`: time and randomness come in as arguments there too.
const Set<String> forbiddenInApplication = {
  'dart:core::DateTime.now',
  'dart:core::DateTime.timestamp',
  'dart:core::Stopwatch',
  'dart:math::Random',
};

const flutterNavigatorLibrary = 'package:flutter/src/widgets/navigator.dart';
const flutterCupertinoRouteLibrary = 'package:flutter/src/cupertino/route.dart';
const popScopeIdentifier = 'package:flutter/src/widgets/pop_scope.dart::PopScope';
const goRouterLibraryPrefix = 'package:go_router/';

const navigationIdentifiers = <String, Map<String, Set<String>>>{
  'arch:nav-imperative': {
    flutterNavigatorLibrary: {'Navigator.push', 'Navigator.pop', 'NavigatorState.push', 'NavigatorState.pop'},
    'package:flutter/src/material/dialog.dart': {'showDialog'},
    'package:flutter/src/material/bottom_sheet.dart': {'showModalBottomSheet'},
    'package:flutter/src/widgets/routes.dart': {'showGeneralDialog'},
  },
  'arch:nav-cupertino': {
    flutterCupertinoRouteLibrary: {'CupertinoPageTransitionsBuilder', 'CupertinoPageRoute'},
  },
};

/// Route constructors that accept settings without requiring a Page.
const navigationRouteTypes = <String, Set<String>>{
  'package:flutter/src/material/page.dart': {'MaterialPageRoute'},
  'package:flutter/src/material/dialog.dart': {'DialogRoute'},
  'package:flutter/src/material/bottom_sheet.dart': {'ModalBottomSheetRoute'},
  'package:flutter/src/widgets/pages.dart': {'PageRouteBuilder'},
  'package:flutter/src/widgets/routes.dart': {'RawDialogRoute'},
  flutterCupertinoRouteLibrary: {'CupertinoModalPopupRoute', 'CupertinoDialogRoute'},
  'package:flutter/src/cupertino/sheet.dart': {'CupertinoSheetRoute'},
};

/// Real clocks and timers, as `<library>::<Name>` or `<library>::<Type>.<member>`. Time reaches `ilchon_core`
/// and `ilchon_testkit` as an argument or a fake clock, so neither may read it.
const Set<String> forbiddenClockIdentifiers = {
  'dart:core::DateTime.now',
  'dart:async::Timer',
  'dart:async::Future.delayed',
  'dart:core::Stopwatch',
  'dart:io::sleep',
  'dart:async::Zone.createTimer',
};

/// Folders of `ilchon_core` and `ilchon_testkit` (relative to the package) where [forbiddenClockIdentifiers] apply.
const Set<String> clockFolders = {'lib', 'test'};

/// Ways to wait for real time. Tests move a fake clock instead.
const Set<String> forbiddenRealTimeIdentifiers = {
  'dart:core::DateTime.now',
  'dart:async::Future.delayed',
  'dart:async::Timer',
  'dart:async::Timer.periodic',
  'dart:core::Stopwatch',
  'dart:io::sleep',
};

/// `WidgetTester.runAsync`, matched by name: `flutter_test` does not resolve in a pure package.
const String realTimeRunAsync = 'WidgetTester.runAsync';

/// `testWidgets` already enables semantics (`semanticsEnabled: true`) and disposes the handle after the body, so a
/// handle taken by hand is redundant and its disposal can only be got wrong (tear-downs run after the check).
const String semanticsHandleCall = 'ensureSemantics';

/// Where tests live, relative to the workspace root, as `<parent>/*/test` or `tool/test`.
const Set<String> realTimeParents = {'packages', 'apps'};

/// The one file that may wait for real time and read the clock. It is excused from both rules above.
const String waitUntilPath = 'packages/ilchon_testkit/lib/src/realtime/wait_until.dart';

/// Folders (at any depth) whose files may import [waitUntilPath] and wait for real time. A web test lives in
/// `test/test_realtime/`: `flutter test --platform chrome` compiles only files under `test/`.
const Set<String> realTimeFolders = {'integration_test', 'test_realtime'};
