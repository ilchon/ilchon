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
    return DecoratedBox(
      decoration: BoxDecoration(color: colors.segmentedBg, borderRadius: BorderRadius.circular(IlchonRadius.md)),
      child: Padding(
        padding: const EdgeInsets.all(IlchonSpace.space4),
        child: Row(
          children: [
            for (final segment in segments)
              Expanded(
                child: Semantics(
                  button: true,
                  selected: segment.value == selected,
                  label: segment.label,
                  child: ExcludeSemantics(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => onChanged(segment.value),
                      child: Container(
                        height: IlchonSize.controlMd - IlchonSpace.space4,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: segment.value == selected ? colors.segmentedSelected : null,
                          borderRadius: BorderRadius.circular(IlchonRadius.sm),
                        ),
                        child: Text(
                          segment.label,
                          style: theme.text.body2.copyWith(
                            color: segment.value == selected ? colors.segmentedSelectedText : colors.segmentedText,
                            fontWeight: theme.typography.weightBold,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
