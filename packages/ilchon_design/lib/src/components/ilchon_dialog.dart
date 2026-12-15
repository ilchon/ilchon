library;

import 'package:flutter/semantics.dart' show SemanticsRole;
import 'package:material_ui/material_ui.dart';

import '../coconut/coconut_popup.dart';
import '../theme/ilchon_theme.dart';
import '../tokens/tokens.g.dart';

/// Confirm dialog content rendered inside a declarative `DialogPage` or [IlchonConfirmOverlay].
///
/// [destructive] paints the confirm action in the danger text color.
final class IlchonConfirmDialog extends StatelessWidget {
  const IlchonConfirmDialog({
    super.key,
    required this.title,
    required this.confirmLabel,
    required this.cancelLabel,
    required this.onConfirm,
    required this.onCancel,
    this.message,
    this.destructive = false,
    this.busy = false,
    this.keepKoreanWordBreak = false,
    this.body,
  });

  final String title;
  final String? message;
  final String confirmLabel;
  final String cancelLabel;
  final VoidCallback onConfirm;
  final VoidCallback onCancel;
  final bool destructive;
  final bool busy;
  final bool keepKoreanWordBreak;
  final Widget? body;

  @override
  Widget build(BuildContext context) {
    final theme = IlchonTheme.of(context);
    return CoconutPopup(
      backgroundColor: theme.colors.sheet,
      title: title,
      description: message ?? '',
      keepKoreanWordBreak: keepKoreanWordBreak,
      leftButtonText: cancelLabel,
      rightButtonText: confirmLabel,
      rightButtonColor: destructive ? theme.colors.dangerText : theme.colors.text,
      leftButtonEnabled: !busy,
      rightButtonEnabled: !busy,
      rightButtonLoading: busy,
      onTapLeft: onCancel,
      onTapRight: onConfirm,
      body: body,
    );
  }
}

/// Renders a modal barrier and centered [dialog] card inside screens that live outside the router.
final class IlchonConfirmOverlay extends StatelessWidget {
  const IlchonConfirmOverlay({super.key, required this.dialog, this.onDismiss});

  final Widget dialog;
  final VoidCallback? onDismiss;

  @override
  Widget build(BuildContext context) {
    final colors = IlchonTheme.of(context).colors;
    return Stack(
      children: [
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onDismiss,
            child: ColoredBox(color: colors.backdrop),
          ),
        ),
        Center(
          child: Padding(
            padding: const EdgeInsets.all(IlchonSpace.space20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: IlchonSize.dialog),
              child: Semantics(
                role: SemanticsRole.dialog,
                scopesRoute: true,
                explicitChildNodes: true,
                child: Material(
                  color: colors.sheet,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(IlchonRadius.dialog)),
                  clipBehavior: Clip.antiAlias,
                  child: dialog,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}
