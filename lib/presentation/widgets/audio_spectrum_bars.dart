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
  Widget build(BuildContext context) {
    final basePhase = positionMs / 180 + (seedKey.hashCode % 997);
    final levels = List.generate(barCount, (i) {
      final phase = basePhase + i * 0.83;
      return isPlaying
          ? 0.15 +
                0.85 * ((math.sin(phase) + math.sin(phase * 0.47 + i) + 2) / 4)
          : 0.06;
    });
    final barColor = color ?? Theme.of(context).colorScheme.primary;
    return RepaintBoundary(
      child: TweenAnimationBuilder<List<double>>(
        tween: _SpectrumTween(levels),
        duration: const Duration(milliseconds: 160),
        curve: Curves.easeOut,
        builder: (context, values, child) => CustomPaint(
          size: Size(barCount * 6, height),
          painter: _SpectrumPainter(values, barColor),
        ),
      ),
    );
  }
}

class _SpectrumTween extends Tween<List<double>> {
  _SpectrumTween(List<double> levels) : super(end: levels);

  @override
  List<double> lerp(double t) => List.generate(end!.length, (i) {
    final target = end![i];
    final start = i < begin!.length ? begin![i] : target;
    return start + (target - start) * t;
  });
}

class _SpectrumPainter extends CustomPainter {
  const _SpectrumPainter(this.levels, this.color);

  final List<double> levels;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    for (var i = 0; i < levels.length; i++) {
      final height = math.max(1.0, size.height * levels[i]);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(i * 6 + 1.5, size.height - height, 3, height),
          const Radius.circular(2),
        ),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_SpectrumPainter oldDelegate) =>
      oldDelegate.levels != levels || oldDelegate.color != color;
}
