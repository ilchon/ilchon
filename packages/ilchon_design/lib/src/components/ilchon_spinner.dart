library;

import 'package:material_ui/material_ui.dart';

import '../theme/ilchon_theme.dart';
import '../tokens/tokens.g.dart';

/// Indeterminate progress. Pass [semanticLabel] when it is the only sign that something is loading.
final class IlchonSpinner extends StatelessWidget {
  const IlchonSpinner({super.key, this.size = IlchonSpace.space24, this.color, this.semanticLabel});

  final double size;
  final Color? color;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final spinner = SizedBox.square(
      dimension: size,
      child: CircularProgressIndicator(
        strokeWidth: IlchonStroke.strong,
        color: color ?? IlchonTheme.of(context).colors.text,
        semanticsLabel: semanticLabel,
      ),
    );
    return semanticLabel == null ? ExcludeSemantics(child: spinner) : spinner;
  }
}
