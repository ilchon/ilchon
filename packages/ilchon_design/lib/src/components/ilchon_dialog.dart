library;

import 'package:material_ui/material_ui.dart';

import '../coconut/coconut_popup.dart';
import '../theme/ilchon_theme.dart';
import '../tokens/tokens.g.dart';

/// Confirm dialog. [destructive] paints the confirm action in the danger text color.
final class IlchonConfirmDialog extends StatelessWidget {
  const IlchonConfirmDialog({
    super.key,
    required this.title,
    required this.confirmLabel,
    required this.cancelLabel,
    this.message,
    this.destructive = false,
    this.keepKoreanWordBreak = false,
  });

  final String title;
  final String? message;
  final String confirmLabel;
  final String cancelLabel;
  final bool destructive;
  final bool keepKoreanWordBreak;

  @override
  Widget build(BuildContext context) {
    final theme = IlchonTheme.of(context);
    return Dialog(
      backgroundColor: theme.colors.sheet,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(IlchonRadius.dialog)),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: IlchonSize.dialog),
        child: CoconutPopup(
          backgroundColor: theme.colors.sheet,
          title: title,
          description: message ?? '',
          keepKoreanWordBreak: keepKoreanWordBreak,
          leftButtonText: cancelLabel,
          rightButtonText: confirmLabel,
          rightButtonColor: destructive ? theme.colors.dangerText : theme.colors.text,
          onTapLeft: () => Navigator.of(context).pop(false),
          onTapRight: () => Navigator.of(context).pop(true),
        ),
      ),
    );
  }
}

/// Resolves true on confirm, false on cancel or dismissal.
Future<bool> showIlchonConfirmDialog(
  BuildContext context, {
  required String title,
  required String confirmLabel,
  required String cancelLabel,
  String? message,
  bool destructive = false,
  bool keepKoreanWordBreak = false,
}) async {
  final confirmed = await showDialog<bool>(
    context: context,
    barrierColor: IlchonTheme.of(context).colors.backdrop,
    builder: (_) => IlchonConfirmDialog(
      title: title,
      message: message,
      confirmLabel: confirmLabel,
      cancelLabel: cancelLabel,
      destructive: destructive,
      keepKoreanWordBreak: keepKoreanWordBreak,
    ),
  );
  return confirmed ?? false;
}
