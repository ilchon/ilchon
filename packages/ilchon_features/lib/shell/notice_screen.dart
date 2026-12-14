import 'package:flutter/widgets.dart';
import 'package:ilchon_design/ilchon_design.dart';

import '../l10n/generated/ilchon_localizations.dart';
import '../settings/settings_view_models.dart' show copyToClipboard;
import '../setup/setup_view_models.dart' show CopyText;

/// A centered notice with its actions, for screens that stand in place of the app.
final class NoticeScreen extends StatelessWidget {
  const NoticeScreen({super.key, this.title, required this.body, this.actions = const []});

  final String? title;
  final String body;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final theme = IlchonTheme.of(context);
    final title = this.title;
    return ColoredBox(
      color: theme.colors.bg,
      child: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(IlchonSpace.space24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: IlchonSize.appMaxWidth),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (title != null) ...[
                    Text(
                      title,
                      textAlign: TextAlign.center,
                      style: theme.text.heading3.copyWith(color: theme.colors.text),
                    ),
                    const SizedBox(height: IlchonSpace.space12),
                  ],
                  IlchonText(
                    body,
                    textAlign: TextAlign.center,
                    style: theme.text.body1.copyWith(color: theme.colors.text),
                  ),
                  if (actions.isNotEmpty) const SizedBox(height: IlchonSpace.space24),
                  for (final action in actions) ...[action, const SizedBox(height: IlchonSpace.space8)],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Copies [log] and tells the person whether it worked.
final class CopyLogButton extends StatelessWidget {
  const CopyLogButton({super.key, required this.log, this.copy = copyToClipboard});

  final String log;
  final CopyText copy;

  @override
  Widget build(BuildContext context) {
    final l10n = IlchonLocalizations.of(context)!;
    return IlchonButton(
      label: l10n.uiCopyLogCopy,
      variant: IlchonButtonVariant.secondary,
      onPressed: () async {
        final copied = await copy(log);
        if (!context.mounted) return;
        showIlchonToast(
          context,
          copied ? l10n.uiCopyLogCopied : l10n.uiCopyLogFailed,
          level: copied ? CoconutToastLevel.success : CoconutToastLevel.error,
          showIcon: true,
        );
      },
    );
  }
}
