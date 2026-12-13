library;

import 'package:material_ui/material_ui.dart';

import '../theme/ilchon_theme.dart';
import '../tokens/tokens.g.dart';
import 'ilchon_icon.dart';
import 'ilchon_shrink_button.dart';

/// A rounded surface that groups controls with inset dividers.
final class IlchonButtonGroup extends StatelessWidget {
  const IlchonButtonGroup({
    super.key,
    required this.children,
    this.backgroundColor,
    this.borderRadius = IlchonRadius.card,
  });

  final List<Widget> children;
  final Color? backgroundColor;
  final double borderRadius;

  @override
  Widget build(BuildContext context) {
    final colors = IlchonTheme.of(context).colors;
    final radius = BorderRadius.circular(borderRadius);
    final divider = Padding(
      padding: const EdgeInsets.symmetric(horizontal: IlchonSpace.space20),
      child: SizedBox(
        height: IlchonStroke.regular,
        child: ColoredBox(color: colors.divider),
      ),
    );
    return ClipRRect(
      borderRadius: radius,
      child: DecoratedBox(
        decoration: BoxDecoration(color: backgroundColor ?? colors.homeSurface, borderRadius: radius),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var index = 0; index < children.length; index++) ...[if (index > 0) divider, children[index]],
          ],
        ),
      ),
    );
  }
}

/// A grouped setting or action with optional supporting details and a trailing value.
final class IlchonGroupRow extends StatelessWidget {
  const IlchonGroupRow({
    super.key,
    required this.title,
    this.subtitle,
    this.description,
    this.leading,
    this.trailing,
    this.valueText,
    this.showChevron = false,
    this.destructive = false,
    this.onTap,
    this.semanticLabel,
    this.padding,
  });

  final String title;
  final String? subtitle;
  final String? description;
  final Widget? leading;
  final Widget? trailing;
  final String? valueText;
  final bool showChevron;
  final bool destructive;
  final VoidCallback? onTap;

  /// Accessible name of a tappable row; defaults to [title], [valueText] and [subtitle] read together.
  final String? semanticLabel;
  final EdgeInsetsGeometry? padding;

  String get _defaultSemanticLabel => [
    title,
    if (valueText case final valueText? when valueText.isNotEmpty) valueText,
    if (subtitle case final subtitle? when subtitle.isNotEmpty) subtitle,
  ].join(', ');

  @override
  Widget build(BuildContext context) {
    final theme = IlchonTheme.of(context);
    final colors = theme.colors;
    final gap = const SizedBox(width: IlchonSpace.space12);
    final content = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: IlchonSize.touch),
      child: Padding(
        padding: padding ?? const EdgeInsets.symmetric(horizontal: IlchonSpace.space20, vertical: IlchonSpace.space16),
        child: Row(
          children: [
            if (leading case final leading?) ...[leading, gap],
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: theme.text.body1.copyWith(
                      color: destructive ? colors.dangerText : colors.text,
                      fontWeight: theme.typography.weightBold,
                    ),
                  ),
                  if (subtitle case final subtitle?)
                    Text(subtitle, style: theme.text.body3.copyWith(color: colors.textDim)),
                  if (description case final description?)
                    Text(description, style: theme.text.body3.copyWith(color: colors.textDim)),
                ],
              ),
            ),
            if (valueText case final valueText?) ...[
              gap,
              Flexible(
                child: Text(valueText, style: theme.text.body2.copyWith(color: colors.textDim)),
              ),
            ],
            if (trailing case final trailing?) ...[gap, trailing],
            if (showChevron) ...[
              gap,
              IlchonIcon(IlchonIconKind.chevronRight, size: IlchonSpace.space16, color: colors.textFaint),
            ],
          ],
        ),
      ),
    );

    return onTap == null
        ? content
        : IlchonShrinkButton(
            onPressed: onTap,
            borderRadius: IlchonRadius.md,
            semanticLabel: semanticLabel ?? _defaultSemanticLabel,
            child: content,
          );
  }
}
