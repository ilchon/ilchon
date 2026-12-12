library;

import 'package:material_ui/material_ui.dart';

import '../theme/ilchon_theme.dart';
import '../tokens/tokens.g.dart';

/// Grouping surface; tappable when [onTap] is set, in which case [semanticLabel] names it.
final class IlchonCard extends StatelessWidget {
  const IlchonCard({
    super.key,
    required this.child,
    this.onTap,
    this.semanticLabel,
    this.padding = const EdgeInsets.all(IlchonSpace.space16),
  }) : assert(onTap == null || semanticLabel != null, 'A tappable card needs an accessible name');

  final Widget child;
  final VoidCallback? onTap;
  final String? semanticLabel;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final content = Padding(padding: padding, child: child);
    return Card(
      margin: EdgeInsets.zero,
      elevation: 0,
      color: IlchonTheme.of(context).colors.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(IlchonRadius.md)),
      clipBehavior: Clip.antiAlias,
      child: onTap == null
          ? content
          : Semantics(
              button: true,
              label: semanticLabel,
              excludeSemantics: true,
              onTap: onTap,
              child: InkWell(
                onTap: onTap,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: IlchonSize.touch),
                  child: content,
                ),
              ),
            ),
    );
  }
}
