library;

import 'package:material_ui/material_ui.dart';

import '../coconut/coconut_toast_banner.dart';
import '../theme/ilchon_theme.dart';
import '../tokens/tokens.g.dart';

/// Hides any active toast so newly opened modals are not obscured.
void hideIlchonToast(BuildContext context) => ScaffoldMessenger.maybeOf(context)?.hideCurrentSnackBar();

/// Shows a short message; the snack bar announces itself to screen readers. Replaces any toast still visible.
ScaffoldFeatureController<SnackBar, SnackBarClosedReason> showIlchonToast(
  BuildContext context,
  String message, {
  Duration duration = const Duration(seconds: 4),
  CoconutToastLevel level = CoconutToastLevel.info,
  bool showIcon = false,
}) {
  final theme = IlchonTheme.of(context);
  final colors = theme.colors;
  final borderColor = level == CoconutToastLevel.info ? colors.toastBorder : level.borderColor(colors);
  final (iconData, iconColor) = switch (level) {
    CoconutToastLevel.info => (Icons.info_outline, colors.toastText),
    CoconutToastLevel.warning => (Icons.warning_amber_rounded, colors.warning),
    CoconutToastLevel.error => (Icons.error_outline, colors.danger),
    CoconutToastLevel.success => (Icons.check_circle_outline, colors.success),
  };
  final text = Text(message, style: theme.text.body2.copyWith(color: colors.toastText));
  final messenger = ScaffoldMessenger.of(context)..hideCurrentSnackBar();
  return messenger.showSnackBar(
    SnackBar(
      content: showIcon
          ? Row(
              children: [
                Icon(iconData, size: IlchonSpace.space16, color: iconColor),
                const SizedBox(width: IlchonSpace.space8),
                Expanded(child: text),
              ],
            )
          : text,
      duration: duration,
      behavior: SnackBarBehavior.floating,
      backgroundColor: colors.toastBg,
      elevation: 0,
      margin: const EdgeInsets.all(IlchonSpace.page),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(IlchonRadius.md),
        side: BorderSide(color: borderColor, width: IlchonStroke.regular),
      ),
    ),
  );
}
