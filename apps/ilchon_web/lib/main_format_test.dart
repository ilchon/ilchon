import 'dart:async';

import 'package:ilchon_core/ilchon_core.dart';
import 'package:web/web.dart' as web;

import 'adapters/page_web.dart';
import 'adapters/theme_pref_web.dart';
import 'composition_root.dart';
import 'run_with_crash_screen.dart';

const _probeKey = 'ui:memo';
const _pauseKey = 'ilchon-e2e-pause-migration';

void main() {
  final theme = createWebThemeController();
  runWithCrashScreen(
    themeController: theme,
    start: (showApp) => runDeployIlchon(
      showApp: showApp,
      themeController: theme,
      domainStorage: (
        target: 2,
        registry: {
          1: (records) => {
            if (!records.containsKey(_probeKey))
              _probeKey: encodeRecord(_probeKey, {'tab': 'board', 'room': null, 'draft': ''}),
          },
        },
        onStage: (stage) async {
          final storage = web.window.sessionStorage;
          if (storage.getItem(_pauseKey) != stage.name) return;
          storage.removeItem(_pauseKey);
          _observe('migration', stage.name);
          await Completer<void>().future;
        },
        onReady: (lock, kv) async {
          final schema = await lock.readSchema();
          final value = await kv.get(_probeKey);
          if (schema != null && decodeRecord('meta:schema', schema) == 2) _observe('schema', '2');
          if (value != null && decodeRecord(_probeKey, value) != null) _observe('migration-record', 'present');
          if (await lock.readSnapshot() == null) _observe('migration', 'complete');
        },
      ),
    ),
    reload: reloadPage,
    onFirstFrame: dismissBootSplash,
    logErrors: false,
  );
}

void _observe(String name, String status) => web.document.documentElement!.setAttribute('data-ilchon-$name', status);
