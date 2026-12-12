library;

import 'package:material_ui/material_ui.dart';

import '../components/ilchon_icon.dart';
import '../tokens/tokens.g.dart';

/// The visible close control of a layer. Its semantics identifier lets browser tests and screen readers find it.
final class IlchonCloseButton extends StatelessWidget {
  const IlchonCloseButton({super.key, required this.label, required this.onPressed});

  static const String semanticsIdentifier = 'nav-close';

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      identifier: semanticsIdentifier,
      container: true,
      child: IconButton(
        onPressed: onPressed,
        tooltip: label,
        constraints: const BoxConstraints.tightFor(width: IlchonSize.touch, height: IlchonSize.touch),
        icon: const IlchonIcon(IlchonIconKind.close),
      ),
    );
  }
}

/// A layer's content under an optional close row. Without [onClose] the layer has no close control.
final class IlchonLayerBody extends StatelessWidget {
  const IlchonLayerBody({
    super.key,
    required this.child,
    required this.closeLabel,
    required this.onClose,
    this.header,
    this.fill = false,
  });

  final Widget child;
  final String closeLabel;
  final VoidCallback? onClose;
  final Widget? header;

  /// Whether [child] takes all remaining height (a full screen) or only what it needs (a sheet or dialog).
  final bool fill;

  @override
  Widget build(BuildContext context) {
    final onClose = this.onClose;
    final header = this.header;
    return Column(
      mainAxisSize: fill ? MainAxisSize.max : MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (header != null) header,
        if (onClose != null)
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: IlchonCloseButton(label: closeLabel, onPressed: onClose),
          ),
        if (fill) Expanded(child: child) else Flexible(child: child),
      ],
    );
  }
}
