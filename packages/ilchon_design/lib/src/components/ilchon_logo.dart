library;

import 'package:material_ui/material_ui.dart';

import '../theme/ilchon_theme.dart';

/// Display sizes for [IlchonWordmark]. Both exceed the 128 px minimum width brand rule.
enum IlchonWordmarkSize {
  compact(36),
  hero(48);

  const IlchonWordmarkSize(this.height);
  final double height;
}

/// Display sizes for [IlchonBrandMark]. All meet the 32 px minimum symbol rule.
enum IlchonBrandMarkSize {
  sm(32),
  md(44),
  lg(56);

  const IlchonBrandMarkSize(this.dimension);
  final double dimension;
}

const String _lightWordmarkAsset = 'assets/brand/ilchon-wordmark-1200.png';
const String _darkWordmarkAsset = 'assets/brand/ilchon-wordmark-inverse-1200.png';
const String _brandMarkAsset = 'assets/brand/ilchon-mark-512.png';

/// Rounded `ilchon` wordmark with the lime candy mark over `i`, switching artwork for light and dark backgrounds.
final class IlchonWordmark extends StatelessWidget {
  const IlchonWordmark({super.key, this.size = IlchonWordmarkSize.compact, this.semanticLabel, this.header = false});

  final IlchonWordmarkSize size;
  final String? semanticLabel;
  final bool header;

  @override
  Widget build(BuildContext context) {
    final isDark = IlchonTheme.of(context).colors.brightness == Brightness.dark;
    final image = Image.asset(
      isDark ? _darkWordmarkAsset : _lightWordmarkAsset,
      package: 'ilchon_design',
      height: size.height,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.medium,
      excludeFromSemantics: true,
    );
    final label = semanticLabel;
    if (label == null) return ExcludeSemantics(child: image);
    return Semantics(header: header, image: !header, label: label, child: image);
  }
}

/// Standalone lime candy symbol mark.
final class IlchonBrandMark extends StatelessWidget {
  const IlchonBrandMark({super.key, this.size = IlchonBrandMarkSize.md, this.semanticLabel});

  final IlchonBrandMarkSize size;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final image = Image.asset(
      _brandMarkAsset,
      package: 'ilchon_design',
      width: size.dimension,
      height: size.dimension,
      fit: BoxFit.contain,
      filterQuality: FilterQuality.medium,
      excludeFromSemantics: true,
    );
    final label = semanticLabel;
    if (label == null) return ExcludeSemantics(child: image);
    return Semantics(image: true, label: label, child: image);
  }
}
