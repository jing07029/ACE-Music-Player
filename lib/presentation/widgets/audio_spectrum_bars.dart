import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// Progress-driven decorative waveform; does not sample audio or schedule tickers.
class AudioSpectrumBars extends StatelessWidget {
  const AudioSpectrumBars({
    super.key,
    required this.isPlaying,
    required this.positionMs,
    required this.seedKey,
    this.barCount = 16,
    this.height = 24,
    this.color,
  }) : assert(barCount > 0),
       assert(height > 0);
  final bool isPlaying;
  final int positionMs, barCount;
  final String seedKey;
  final double height;
  final Color? color;
  @override
  Widget build(BuildContext context) => SizedBox(
    height: height,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: List.generate(barCount, (i) {
        final phase = positionMs / 180 + (seedKey.hashCode % 997) + i * 0.83;
        final level = isPlaying
            ? 0.15 +
                  0.85 *
                      ((math.sin(phase) + math.sin(phase * 0.47 + i) + 2) / 4)
            : 0.06;
        return AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          curve: Curves.easeOut,
          width: 3,
          height: math.max(1, height * level),
          margin: const EdgeInsets.symmetric(horizontal: 1.5),
          decoration: BoxDecoration(
            color: color ?? Theme.of(context).colorScheme.primary,
            borderRadius: BorderRadius.circular(2),
          ),
        );
      }),
    ),
  );
}
