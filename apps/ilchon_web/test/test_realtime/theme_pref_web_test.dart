@Tags(['web'])
@TestOn('browser')
library;

import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:flutter_test/flutter_test.dart';
import 'package:ilchon_features/ilchon_features.dart';
import 'package:ilchon_web/adapters/theme_pref_web.dart';
import 'package:web/web.dart' as web;

void main() {
  const key = 'ilchon.theme';
  final store = web.window.localStorage;

  setUp(() {
    final previous = store.getItem(key);
    store.removeItem(key);
    addTearDown(() {
      if (previous == null) {
        store.removeItem(key);
      } else {
        store.setItem(key, previous);
      }
    });
  });

  for (final system in IlchonAppearance.values) {
    test('defaults to light regardless of system $system when no preference is saved', () {
      final original = globalContext['matchMedia'];
      final yes = web.window.matchMedia('all');
      final no = web.window.matchMedia('not all');
      addTearDown(() => globalContext['matchMedia'] = original);
      globalContext['matchMedia'] = ((
        JSString query,
      ) => query.toDart == '(prefers-color-scheme: dark)' && system == IlchonAppearance.dark ? yes : no).toJS;

      expect(loadWebAppearance(), IlchonAppearance.light);
      store.setItem(key, 'invalid');
      expect(loadWebAppearance(), IlchonAppearance.light);
      for (final saved in IlchonAppearance.values) {
        store.setItem(key, saved.name);
        expect(loadWebAppearance(), saved);
      }
    });
  }

  test('initialization and changes update the root and both theme colors', () {
    final style = (web.document.documentElement! as web.HTMLElement).style;
    final background = style.backgroundColor;
    final boot = style.getPropertyValue('--boot-bg');
    addTearDown(() {
      style.backgroundColor = background;
      style.setProperty('--boot-bg', boot);
    });
    final metas = [
      for (final scheme in ['light', 'dark'])
        web.HTMLMetaElement()
          ..name = 'theme-color'
          ..media = '(prefers-color-scheme: $scheme)',
    ];
    for (final meta in metas) {
      web.document.head!.appendChild(meta);
      addTearDown(() => meta.remove());
    }
    store.setItem(key, 'dark');
    final controller = createWebThemeController();
    addTearDown(controller.dispose);
    expect(style.backgroundColor, 'rgb(20, 19, 24)');
    expect(style.getPropertyValue('--boot-bg'), '#141318');
    expect(metas.map((m) => m.content), everyElement('#141318'));

    controller.setAppearance(IlchonAppearance.light);
    expect(store.getItem(key), 'light');
    expect(style.backgroundColor, 'rgb(255, 255, 255)');
    expect(metas.map((m) => m.content), everyElement('#FFFFFF'));
  });
}
