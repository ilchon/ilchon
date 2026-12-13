library;

import 'package:material_ui/material_ui.dart';

import '../theme/ilchon_theme.dart';
import '../tokens/tokens.g.dart';

/// One list line; its accessible name is the title and subtitle, and it is tappable when [onTap] is set.
final class IlchonListRow extends StatelessWidget {
  const IlchonListRow({
    super.key,
    required this.title,
    this.subtitle,
    this.leading,
    this.trailing,
    this.onTap,
    this.separateTrailingSemantics = false,
  });

  final String title;
  final String? subtitle;
  final Widget? leading;
  final Widget? trailing;
  final VoidCallback? onTap;

  /// Lets a trailing control expose its own action and accessible name.
  final bool separateTrailingSemantics;

  @override
  Widget build(BuildContext context) {
    final theme = IlchonTheme.of(context);
    final subtitle = this.subtitle;
    final leading = this.leading;
    final trailing = this.trailing;
    final overlay = WidgetStateProperty.resolveWith<Color?>(
      (states) => states.contains(WidgetState.pressed) ? theme.colors.pressedOverlay : null,
    );
    final details = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: theme.text.body1.copyWith(color: theme.colors.text, fontWeight: theme.typography.weightBold),
        ),
        if (subtitle != null) Text(subtitle, style: theme.text.body2.copyWith(color: theme.colors.textDim)),
      ],
    );
    final content = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: IlchonSize.row),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: IlchonSpace.space20, vertical: IlchonSpace.space16),
        child: Row(
          children: [
            if (leading != null) ...[leading, const SizedBox(width: IlchonSpace.space12)],
            Expanded(
              child: separateTrailingSemantics ? ExcludeSemantics(child: IgnorePointer(child: details)) : details,
            ),
            if (trailing != null) ...[
              const SizedBox(width: IlchonSpace.space12),
              separateTrailingSemantics ? Semantics(container: true, child: trailing) : trailing,
            ],
          ],
        ),
      ),
    );
    if (!separateTrailingSemantics) {
      return MergeSemantics(
        child: InkWell(onTap: onTap, overlayColor: overlay, child: content),
      );
    }

    return Stack(
      children: [
        Positioned.fill(
          child: MergeSemantics(
            child: InkWell(
              onTap: onTap,
              overlayColor: overlay,
              child: Semantics(label: subtitle == null ? title : '$title\n$subtitle'),
            ),
          ),
        ),
        content,
      ],
    );
  }
}
