library;

import 'package:material_ui/material_ui.dart';

import '../theme/ilchon_theme.dart';
import '../tokens/tokens.g.dart';

/// The icons the first screens need; features pick one by name instead of importing material icons.
enum IlchonIconKind {
  back(Icons.arrow_back),
  close(Icons.close),
  copy(Icons.content_copy),
  check(Icons.check),
  warning(Icons.warning_amber_rounded),
  eye(Icons.visibility_outlined),
  eyeOff(Icons.visibility_off_outlined),
  lock(Icons.lock_outline);

  const IlchonIconKind(this.data);

  final IconData data;
}

/// Decorative unless [semanticLabel] is set.
final class IlchonIcon extends StatelessWidget {
  const IlchonIcon(this.kind, {super.key, this.semanticLabel, this.size = IlchonSpace.space24, this.color});

  final IlchonIconKind kind;
  final String? semanticLabel;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) =>
      Icon(kind.data, size: size, color: color ?? IlchonTheme.of(context).colors.text, semanticLabel: semanticLabel);
}
