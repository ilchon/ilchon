library;

import 'package:material_ui/material_ui.dart';

import '../theme/ilchon_theme.dart';
import '../tokens/tokens.g.dart';

/// Corner style of an [IlchonChip].
enum IlchonChipShape { pill, rounded }

/// A small tappable pill that is on or off, for picking several of a few.
final class IlchonChip extends StatelessWidget {
  const IlchonChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.shape = IlchonChipShape.pill,
  });

  final String label;
  final bool selected;
  final VoidCallback? onTap;
  final IlchonChipShape shape;

  @override
  Widget build(BuildContext context) {
    final theme = IlchonTheme.of(context);
    final colors = theme.colors;
    final isDark = colors.brightness == Brightness.dark;
    final selectedFill = isDark ? colors.primary : colors.segmentedSelected;
    final selectedText = isDark ? colors.onPrimary : colors.segmentedSelectedText;
    final reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) == true;
    final radius = shape == IlchonChipShape.pill ? IlchonRadius.pill : IlchonRadius.sm;
    return Semantics(
      button: true,
      selected: selected,
      label: label,
      child: ExcludeSemantics(
        child: MouseRegion(
          cursor: onTap == null ? SystemMouseCursors.basic : SystemMouseCursors.click,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: IlchonSize.controlMd),
              child: AnimatedContainer(
                duration: reduceMotion ? Duration.zero : IlchonMotion.durationPress,
                curve: IlchonMotion.easingOut,
                decoration: BoxDecoration(
                  color: selected ? selectedFill : colors.surfaceMuted,
                  borderRadius: BorderRadius.circular(radius),
                  border: Border.all(color: selected ? selectedFill : colors.border, width: IlchonStroke.regular),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: IlchonSpace.space16, vertical: IlchonSpace.space8),
                  child: Center(
                    widthFactor: 1,
                    child: Text(
                      label,
                      style: theme.text.body2.copyWith(
                        color: selected ? selectedText : colors.text,
                        fontWeight: selected ? theme.typography.weightBold : null,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
