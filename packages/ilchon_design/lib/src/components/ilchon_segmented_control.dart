library;

import 'package:material_ui/material_ui.dart';

import '../theme/ilchon_theme.dart';
import '../tokens/tokens.g.dart';

/// One choice of an [IlchonSegmentedControl].
final class IlchonSegment<T> {
  const IlchonSegment({required this.value, required this.label});

  final T value;
  final String label;
}

/// A row of exclusive choices; the one equal to [selected] is marked.
final class IlchonSegmentedControl<T> extends StatelessWidget {
  const IlchonSegmentedControl({super.key, required this.segments, required this.selected, required this.onChanged});

  final List<IlchonSegment<T>> segments;
  final T selected;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = IlchonTheme.of(context);
    final colors = theme.colors;
    final count = segments.length;
    final selectedIndex = segments.indexWhere((segment) => segment.value == selected);
    final thumbX = count <= 1 || selectedIndex < 0 ? 0.0 : -1 + 2 * selectedIndex / (count - 1);
    final duration = MediaQuery.disableAnimationsOf(context) ? Duration.zero : IlchonMotion.durationBase;
    return DecoratedBox(
      decoration: BoxDecoration(color: colors.segmentedBg, borderRadius: BorderRadius.circular(IlchonRadius.md)),
      child: Padding(
        padding: const EdgeInsets.all(IlchonSpace.space2),
        child: Stack(
          children: [
            if (count > 0 && selectedIndex >= 0)
              Positioned.fill(
                child: AnimatedAlign(
                  alignment: Alignment(thumbX, 0),
                  duration: duration,
                  curve: IlchonMotion.easingOut,
                  child: FractionallySizedBox(
                    widthFactor: 1 / count,
                    heightFactor: 1,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: colors.segmentedSelected,
                        borderRadius: BorderRadius.circular(IlchonRadius.badge),
                      ),
                    ),
                  ),
                ),
              ),
            Row(
              children: [
                for (final segment in segments)
                  Expanded(
                    child: Semantics(
                      button: true,
                      inMutuallyExclusiveGroup: true,
                      selected: segment.value == selected,
                      label: segment.label,
                      onTap: () => onChanged(segment.value),
                      child: ExcludeSemantics(
                        child: MouseRegion(
                          cursor: SystemMouseCursors.click,
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () => onChanged(segment.value),
                            child: SizedBox(
                              height: IlchonSize.controlMd,
                              child: Center(
                                child: AnimatedDefaultTextStyle(
                                  duration: duration,
                                  curve: IlchonMotion.easingOut,
                                  style: theme.text.body2.copyWith(
                                    color: segment.value == selected
                                        ? colors.segmentedSelectedText
                                        : colors.segmentedText,
                                    fontWeight: theme.typography.weightBold,
                                  ),
                                  child: Text(segment.label, maxLines: 1, overflow: TextOverflow.ellipsis),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
