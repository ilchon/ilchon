library;

import 'package:material_ui/material_ui.dart';

import '../theme/ilchon_theme.dart';
import '../tokens/tokens.g.dart';
import 'ilchon_shrink_button.dart';

/// Grouping surface; tappable when [onTap] is set, in which case [semanticLabel] names it.
final class IlchonCard extends StatelessWidget {
  const IlchonCard({
    super.key,
    required this.child,
    this.onTap,
    this.semanticLabel,
    this.padding = const EdgeInsets.all(IlchonSpace.space16),
    this.color,
    double borderRadius = IlchonRadius.card,
    double? radius,
  }) : borderRadius = radius ?? borderRadius,
       assert(onTap == null || semanticLabel != null, 'A tappable card needs an accessible name');

  final Widget child;
  final VoidCallback? onTap;
  final String? semanticLabel;
  final EdgeInsetsGeometry padding;
  final Color? color;
  final double borderRadius;

  @override
  Widget build(BuildContext context) {
    final content = Padding(padding: padding, child: child);
    final background = color ?? IlchonTheme.of(context).colors.homeSurface;
    if (onTap != null) {
      return Semantics(
        button: true,
        label: semanticLabel,
        excludeSemantics: true,
        onTap: onTap,
        child: IlchonShrinkButton(
          onPressed: onTap,
          borderRadius: borderRadius,
          backgroundColor: background,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: IlchonSize.touch),
            child: content,
          ),
        ),
      );
    }

    return Card(
      margin: EdgeInsets.zero,
      elevation: 0,
      color: background,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(borderRadius)),
      clipBehavior: Clip.antiAlias,
      child: content,
    );
  }
}
