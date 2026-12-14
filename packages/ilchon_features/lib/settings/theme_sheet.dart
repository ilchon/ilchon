library;

import 'package:flutter/widgets.dart';
import 'package:ilchon_design/ilchon_design.dart';
import 'package:provider/provider.dart';

import '../l10n/generated/ilchon_localizations.dart';
import '../navigation/nav_reducer.dart';
import '../navigation/route_table.dart';
import '../setup/setup_view_models.dart' show NavDispatch;
import '../shell/theme_controller.dart';

/// The app's [IlchonThemeController], or null where none is provided; rebuilds [context] when it changes.
IlchonThemeController? watchThemeController(BuildContext context) {
  try {
    return context.watch<IlchonThemeController>();
  } on ProviderNotFoundException {
    return null;
  }
}

/// Whether the app is drawn dark: the chosen appearance, or the ambient theme without a controller.
bool isDarkAppearance(BuildContext context) =>
    watchThemeController(context)?.isDark ?? IlchonTheme.of(context).colors.brightness == Brightness.dark;

/// Picks the light or dark appearance and closes.
final class ThemeSheet extends StatelessWidget {
  const ThemeSheet({super.key, required this.dispatch});

  final NavDispatch dispatch;

  @override
  Widget build(BuildContext context) {
    final l10n = IlchonLocalizations.of(context)!;
    final theme = IlchonTheme.of(context);
    final colors = theme.colors;
    final controller = watchThemeController(context);
    final isDark = isDarkAppearance(context);

    void choose(IlchonAppearance next) {
      controller?.setAppearance(next);
      dispatch(const Close(LayerKind.themeSheet));
    }

    Widget? selectedMark(bool selected) =>
        selected ? IlchonIcon(IlchonIconKind.check, size: IlchonSpace.space20, color: colors.accent) : null;

    return Padding(
      padding: const EdgeInsets.all(IlchonSpace.space24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(l10n.settingsThemeTitle, style: theme.text.heading4.copyWith(color: colors.text)),
          ),
          const SizedBox(height: IlchonSpace.space16),
          IlchonButtonGroup(
            children: [
              Semantics(
                selected: !isDark,
                child: IlchonGroupRow(
                  title: l10n.settingsThemeLight,
                  leading: IlchonIcon(IlchonIconKind.sun, size: IlchonSpace.space20, color: colors.textDim),
                  trailing: selectedMark(!isDark),
                  onTap: () => choose(IlchonAppearance.light),
                ),
              ),
              Semantics(
                selected: isDark,
                child: IlchonGroupRow(
                  title: l10n.settingsThemeDark,
                  leading: IlchonIcon(IlchonIconKind.moon, size: IlchonSpace.space20, color: colors.textDim),
                  trailing: selectedMark(isDark),
                  onTap: () => choose(IlchonAppearance.dark),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
