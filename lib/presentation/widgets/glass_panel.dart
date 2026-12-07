import 'dart:ui';

import 'package:material_ui/material_ui.dart';

/// Restrained Rhine × Folia architectural frosted glass surface:
/// sharp 6–10px corner radius, crisp 1px structural hairline border,
/// translucent dark obsidian tint so wallpapers breathe cleanly behind chrome.
class GlassPanel extends StatelessWidget {
  const GlassPanel({
    required this.child,
    this.borderRadius = const BorderRadius.all(Radius.circular(8)),
    this.blurSigma = 14,
    this.tintOpacity = 0.56,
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
        color: const Color(0xFF0D1118).withValues(alpha: tintOpacity),
        borderRadius: borderRadius,
        border: highlightBorder
            ? Border.all(color: Colors.white.withValues(alpha: 0.11))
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
