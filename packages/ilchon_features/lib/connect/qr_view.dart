library;

import 'package:flutter/widgets.dart';
import 'package:ilchon_design/ilchon_design.dart';

/// Black modules on white with a quiet zone of [quietModules] around them.
final class QrView extends StatelessWidget {
  const QrView({super.key, required this.modules, required this.size, this.quietModules = 4, this.semanticLabel});

  final List<List<bool>> modules;
  final double size;
  final int quietModules;

  /// What a screen reader announces for the code image.
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) =>
      Semantics(container: true, label: semanticLabel, image: true, excludeSemantics: true, child: _image());

  Widget _image() => FittedBox(
    fit: BoxFit.scaleDown,
    child: ClipRRect(
      borderRadius: BorderRadius.circular(IlchonRadius.card),
      child: ColoredBox(
        color: IlchonColors.homeSurface,
        child: Padding(
          padding: const EdgeInsets.all(IlchonSpace.space8),
          child: SizedBox.square(
            dimension: size,
            child: CustomPaint(painter: _QrPainter(modules, quietModules)),
          ),
        ),
      ),
    ),
  );
}

final class _QrPainter extends CustomPainter {
  _QrPainter(this.modules, this.quiet);

  final List<List<bool>> modules;
  final int quiet;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = IlchonColors.homeSurface);
    final n = modules.length;
    if (n == 0) return;
    final cell = size.width / (n + 2 * quiet);
    final paint = Paint()
      ..color = IlchonColors.onPrimary
      ..isAntiAlias = false;
    for (var y = 0; y < n; y++) {
      for (var x = 0; x < modules[y].length; x++) {
        if (!modules[y][x]) continue;
        canvas.drawRect(Rect.fromLTWH((x + quiet) * cell, (y + quiet) * cell, cell + 0.5, cell + 0.5), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_QrPainter old) => !identical(old.modules, modules) || old.quiet != quiet;
}
