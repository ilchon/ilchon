library;

import 'package:material_ui/material_ui.dart';

import '../theme/ilchon_theme.dart';
import '../tokens/tokens.g.dart';

/// An on/off switch. [label] is its accessible name; a null [onChanged] disables it.
final class IlchonToggle extends StatelessWidget {
  const IlchonToggle({super.key, required this.value, required this.onChanged, required this.label});

  final bool value;
  final ValueChanged<bool>? onChanged;
  final String label;

  @override
  Widget build(BuildContext context) {
    final colors = IlchonTheme.of(context).colors;
    final onChanged = this.onChanged;
    final reduceMotion = MediaQuery.maybeDisableAnimationsOf(context) == true;
    return Semantics(
      label: label,
      toggled: value,
      enabled: onChanged != null,
      onTap: onChanged == null ? null : () => onChanged(!value),
      child: ExcludeSemantics(
        child: MouseRegion(
          cursor: onChanged == null ? SystemMouseCursors.basic : SystemMouseCursors.click,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onChanged == null ? null : () => onChanged(!value),
            child: SizedBox(
              width: IlchonSize.touch + IlchonSpace.space8,
              height: IlchonSize.touch,
              child: Center(
                child: AnimatedContainer(
                  duration: reduceMotion ? Duration.zero : IlchonMotion.durationPress,
                  curve: IlchonMotion.easingOut,
                  width: IlchonSpace.space48,
                  height: IlchonSpace.space28,
                  padding: const EdgeInsets.all(IlchonSpace.space2),
                  decoration: BoxDecoration(
                    color: value ? colors.switchOnTrack : colors.switchOffTrack,
                    borderRadius: BorderRadius.circular(IlchonRadius.pill),
                  ),
                  alignment: value ? Alignment.centerRight : Alignment.centerLeft,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: value ? colors.switchOnThumb : colors.switchOffThumb,
                      shape: BoxShape.circle,
                    ),
                    child: const SizedBox.square(dimension: IlchonSpace.space24),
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
