import 'package:ilchon_features/ilchon_features.dart';
import 'package:web/web.dart' as web;

const _themeKey = 'ilchon.theme';

/// The appearance saved in this browser. A private or blocked store reads as the light default.
IlchonAppearance loadWebAppearance() {
  try {
    return web.window.localStorage.getItem(_themeKey) == IlchonAppearance.dark.name
        ? IlchonAppearance.dark
        : IlchonAppearance.light;
  } catch (_) {
    return IlchonAppearance.light;
  }
}

/// Saves [appearance] for the next start. A store that refuses keeps the choice for this page only.
void saveWebAppearance(IlchonAppearance appearance) {
  try {
    web.window.localStorage.setItem(_themeKey, appearance.name);
  } catch (_) {
    // The choice still applies until the page closes.
  }
}

/// A controller that starts from the saved appearance and saves every new choice.
IlchonThemeController createWebThemeController() => IlchonThemeController(loadWebAppearance(), saveWebAppearance);
