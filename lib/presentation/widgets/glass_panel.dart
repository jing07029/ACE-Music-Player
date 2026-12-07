import 'dart:ui';

import 'package:material_ui/material_ui.dart';

class GlassPanel extends StatelessWidget {
  const GlassPanel({
    required this.child,
    this.borderRadius = const BorderRadius.all(Radius.circular(20)),
    this.blurSigma = 14,
    this.tintOpacity = 0.65,
    this.highlightBorder = true,
    super.key,
  });
  final Widget child;
  final BorderRadius borderRadius;
  final double blurSigma, tintOpacity;
  final bool highlightBorder;
  @override
  Widget build(BuildContext context) {
    Widget panel = DecoratedBox(
      decoration: BoxDecoration(
        color: const Color(0xFF101725).withValues(alpha: tintOpacity),
        borderRadius: borderRadius,
        border: highlightBorder
            ? Border.all(color: Colors.white.withValues(alpha: 0.12))
            : null,
      ),
      child: Material(type: MaterialType.transparency, child: child),
    );
    if (blurSigma > 0.1) {
      panel = BackdropFilter(
        filter: ImageFilter.blur(sigmaX: blurSigma, sigmaY: blurSigma),
        child: panel,
      );
    }
    return ClipRRect(borderRadius: borderRadius, child: panel);
  }
}
