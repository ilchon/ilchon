library;

import 'package:material_ui/material_ui.dart';

import '../theme/ilchon_theme.dart';
import '../tokens/tokens.g.dart';

/// Shows a short message; the snack bar announces itself to screen readers. Replaces any toast still visible.
ScaffoldFeatureController<SnackBar, SnackBarClosedReason> showIlchonToast(
  BuildContext context,
  String message, {
  Duration duration = const Duration(seconds: 4),
}) {
  final theme = IlchonTheme.of(context);
  final messenger = ScaffoldMessenger.of(context)..hideCurrentSnackBar();
  return messenger.showSnackBar(
    SnackBar(
      content: Text(message, style: theme.text.body2.copyWith(color: theme.colors.toastText)),
      duration: duration,
      behavior: SnackBarBehavior.floating,
      backgroundColor: theme.colors.toastBg,
      elevation: 0,
      margin: const EdgeInsets.all(IlchonSpace.page),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(IlchonRadius.md),
        side: BorderSide(color: theme.colors.toastBorder, width: IlchonStroke.regular),
      ),
    ),
  );
}
