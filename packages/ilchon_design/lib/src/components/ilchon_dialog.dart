library;

import 'package:material_ui/material_ui.dart';

import '../coconut/korean_line_break.dart';
import '../theme/ilchon_theme.dart';
import '../tokens/tokens.g.dart';
import 'ilchon_button.dart';

/// Confirm dialog. [destructive] paints the confirm action in the danger color.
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
    final message = this.message;
    final displayTitle = keepKoreanWordBreak ? keepKoreanWords(title) : title;
    final displayMessage = message != null && keepKoreanWordBreak ? keepKoreanWords(message) : message;
    return Dialog(
      backgroundColor: theme.colors.sheet,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(IlchonRadius.dialog)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: IlchonSize.dialog),
        child: Padding(
          padding: const EdgeInsets.all(IlchonSpace.space24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                header: true,
                child: Text(
                  displayTitle,
                  semanticsLabel: title,
                  textAlign: TextAlign.center,
                  style: theme.text.heading4.copyWith(
                    color: theme.colors.text,
                    fontWeight: theme.typography.weightBold,
                  ),
                ),
              ),
              if (displayMessage != null && message != null) ...[
                const SizedBox(height: IlchonSpace.space8),
                Text(
                  displayMessage,
                  semanticsLabel: message,
                  textAlign: TextAlign.center,
                  style: theme.text.body2.copyWith(color: theme.colors.textDim),
                ),
              ],
              const SizedBox(height: IlchonSpace.space24),
              Row(
                children: [
                  Expanded(
                    child: IlchonButton(
                      label: cancelLabel,
                      variant: IlchonButtonVariant.secondary,
                      onPressed: () => Navigator.of(context).pop(false),
                    ),
                  ),
                  const SizedBox(width: IlchonSpace.space8),
                  Expanded(
                    child: IlchonButton(
                      label: confirmLabel,
                      destructive: destructive,
                      onPressed: () => Navigator.of(context).pop(true),
                    ),
                  ),
                ],
              ),
            ],
          ),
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
