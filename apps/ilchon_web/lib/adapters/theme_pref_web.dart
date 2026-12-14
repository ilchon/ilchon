import 'package:ilchon_features/ilchon_features.dart';
import 'package:web/web.dart' as web;

const _themeKey = 'ilchon.theme';

/// Uses the system appearance on startup until the person chooses a theme.
IlchonAppearance loadWebAppearance() {
  try {
    final saved = web.window.localStorage.getItem(_themeKey);
    if (saved == IlchonAppearance.light.name) return IlchonAppearance.light;
    if (saved == IlchonAppearance.dark.name) return IlchonAppearance.dark;
    return web.window.matchMedia('(prefers-color-scheme: dark)').matches
        ? IlchonAppearance.dark
        : IlchonAppearance.light;
  } catch (_) {
    return IlchonAppearance.light;
  }
}

/// Keeps the page and both system-specific browser bars aligned with the app.
void syncWebThemeChrome(IlchonAppearance appearance) {
  final color = appearance == IlchonAppearance.dark ? '#141318' : '#FFFFFF';
  final root = web.document.documentElement as web.HTMLElement?;
  root?.style.backgroundColor = color;
  root?.style.setProperty('--boot-bg', color);
  final metas = web.document.querySelectorAll('meta[name="theme-color"]');
  for (var i = 0; i < metas.length; i++) {
    (metas.item(i)! as web.HTMLMetaElement).content = color;
  }
}

/// Saves [appearance] for the next start. A store that refuses keeps the choice for this page only.
void saveWebAppearance(IlchonAppearance appearance) {
  syncWebThemeChrome(appearance);
  try {
    web.window.localStorage.setItem(_themeKey, appearance.name);
  } catch (_) {
    // The choice still applies until the page closes.
  }
}

/// A controller that starts from the saved appearance and saves every new choice.
IlchonThemeController createWebThemeController() {
  final appearance = loadWebAppearance();
  syncWebThemeChrome(appearance);
  return IlchonThemeController(appearance, saveWebAppearance);
}
