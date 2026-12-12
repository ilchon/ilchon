library;

import 'package:material_ui/material_ui.dart';

import '../theme/ilchon_theme.dart';
import '../tokens/tokens.g.dart';

/// A small tappable pill that is on or off, for picking several of a few.
final class IlchonChip extends StatelessWidget {
  const IlchonChip({super.key, required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = IlchonTheme.of(context);
    final colors = theme.colors;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: ExcludeSemantics(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: IlchonSize.controlMd),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: selected ? colors.primarySoft : colors.bg,
                borderRadius: BorderRadius.circular(IlchonRadius.pill),
                border: Border.all(
                  color: selected ? colors.text : colors.borderStrong,
                  width: selected ? IlchonStroke.strong : IlchonStroke.regular,
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: IlchonSpace.space16, vertical: IlchonSpace.space8),
                child: Center(
                  widthFactor: 1,
                  child: Text(label, style: theme.text.body2.copyWith(color: colors.text)),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
