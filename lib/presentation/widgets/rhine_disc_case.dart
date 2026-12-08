import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../../domain/models/track.dart';
import 'ace_icons.dart';

/// Translucent smoked-acrylic CD jewel-case artwork showcase inspired by
/// Rhine-Music-Database (`detail_dark.png` & `lyrics.png`), featuring
/// architectural hairline ticks, corner crosshairs, spine typography, and a
/// smoothly rotating circular album disc with center polycarbonate hub.
class RhineDiscCase extends StatelessWidget {
  const RhineDiscCase({
    super.key,
    required this.track,
    required this.turns,
    required this.isPlaying,
    this.maxDimension = 300,
  });

  final Track? track;
  final double turns;
  final bool isPlaying;
  final double maxDimension;

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    final coverPath = track?.coverCachePath;

    return ConstrainedBox(
      constraints: BoxConstraints(
        maxWidth: maxDimension * 1.14,
        maxHeight: maxDimension,
      ),
      child: AspectRatio(
        aspectRatio: 1.14,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final h = constraints.maxHeight;
            final w = constraints.maxWidth;
            final discSize = h * 0.80;
            final spineWidth = w * 0.11;

            return Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(6),
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Color.lerp(
                      const Color(0xFF282622),
                      accent,
                      0.14,
                    )!.withValues(alpha: 0.68),
                    const Color(0xFF12151C).withValues(alpha: 0.72),
                    Color.lerp(
                      const Color(0xFF1F222A),
                      accent,
                      0.10,
                    )!.withValues(alpha: 0.62),
                  ],
                ),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.22),
                  width: 1,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.50),
                    blurRadius: 34,
                    offset: const Offset(0, 14),
                  ),
                  BoxShadow(
                    color: accent.withValues(alpha: isPlaying ? 0.16 : 0.06),
                    blurRadius: 40,
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(5),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    // Subtle acrylic diagonal highlight sheen
                    DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          stops: const [0, 0.35, 0.52, 1],
                          colors: [
                            Colors.white.withValues(alpha: 0.10),
                            Colors.transparent,
                            Colors.white.withValues(alpha: 0.04),
                            Colors.transparent,
                          ],
                        ),
                      ),
                    ),
                    // Left architectural jewel-case spine
                    Positioned(
                      left: 0,
                      top: 0,
                      bottom: 0,
                      width: spineWidth,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.04),
                          border: Border(
                            right: BorderSide(
                              color: Colors.white.withValues(alpha: 0.16),
                            ),
                          ),
                        ),
                        child: Center(
                          child: RotatedBox(
                            quarterTurns: 1,
                            child: Text(
                              'ACE // LOCAL ARCHIVE',
                              maxLines: 1,
                              overflow: TextOverflow.clip,
                              style: TextStyle(
                                fontSize: (h * 0.036).clamp(8.0, 11.0),
                                letterSpacing: 2.2,
                                fontFamily: 'monospace',
                                color: Colors.white.withValues(alpha: 0.45),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    // Top-left Rhine label plate
                    Positioned(
                      left: spineWidth + 10,
                      top: 10,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFF0C1016)
                              .withValues(alpha: 0.80),
                          border: Border.all(
                            color: Colors.white.withValues(alpha: 0.18),
                          ),
                        ),
                        child: Text(
                          track?.format.toUpperCase() ?? 'LOCAL',
                          style: TextStyle(
                            fontSize: (h * 0.035).clamp(8.0, 10.5),
                            fontFamily: 'monospace',
                            letterSpacing: 1.2,
                            color: accent,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                    // Precision architectural corner crosshairs (+)
                    Positioned(
                      right: 10,
                      top: 8,
                      child: Text(
                        '+',
                        style: TextStyle(
                          fontSize: 13,
                          fontFamily: 'monospace',
                          color: Colors.white.withValues(alpha: 0.35),
                        ),
                      ),
                    ),
                    Positioned(
                      right: 10,
                      bottom: 8,
                      child: Text(
                        '+',
                        style: TextStyle(
                          fontSize: 13,
                          fontFamily: 'monospace',
                          color: Colors.white.withValues(alpha: 0.35),
                        ),
                      ),
                    ),
                    // Circular spinning optical CD artwork inside jewel tray
                    Positioned.fill(
                      left: spineWidth,
                      child: Center(
                        child: AnimatedRotation(
                          turns: turns,
                          duration: const Duration(milliseconds: 240),
                          child: Container(
                            width: discSize,
                            height: discSize,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.30),
                                width: 1.2,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.45),
                                  blurRadius: 18,
                                ),
                              ],
                            ),
                            child: ClipOval(
                              child: Stack(
                                fit: StackFit.expand,
                                children: [
                                  if (coverPath != null)
                                    Image.file(
                                      File(coverPath),
                                      cacheWidth: 512,
                                      cacheHeight: 512,
                                      fit: BoxFit.cover,
                                      gaplessPlayback: true,
                                      errorBuilder: (_, _, _) =>
                                          _fallbackDisc(accent, discSize),
                                    )
                                  else
                                    _fallbackDisc(accent, discSize),
                                  // Subtle polycarbonate optical sheen
                                  DecoratedBox(
                                    decoration: BoxDecoration(
                                      gradient: LinearGradient(
                                        begin: Alignment.topLeft,
                                        end: Alignment.bottomRight,
                                        colors: [
                                          Colors.white.withValues(alpha: 0.14),
                                          Colors.transparent,
                                          Colors.black.withValues(alpha: 0.18),
                                        ],
                                      ),
                                    ),
                                  ),
                                  // Center CD clamping ring & spindle hole
                                  Center(
                                    child: Container(
                                      width: discSize * 0.24,
                                      height: discSize * 0.24,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: Colors.white.withValues(
                                          alpha: 0.16,
                                        ),
                                        border: Border.all(
                                          color: Colors.white.withValues(
                                            alpha: 0.42,
                                          ),
                                          width: 1,
                                        ),
                                      ),
                                      child: Center(
                                        child: Container(
                                          width: discSize * 0.11,
                                          height: discSize * 0.11,
                                          decoration: BoxDecoration(
                                            shape: BoxShape.circle,
                                            color: const Color(0xFF0E1218),
                                            border: Border.all(
                                              color: Colors.white.withValues(
                                                alpha: 0.35,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _fallbackDisc(Color accent, double size) => DecoratedBox(
    decoration: BoxDecoration(
      gradient: RadialGradient(
        colors: [
          Color.lerp(const Color(0xFF283040), accent, 0.25)!,
          const Color(0xFF10151E),
          const Color(0xFF1C2230),
          const Color(0xFF0B0E14),
        ],
        stops: const [0, 0.55, 0.78, 1],
      ),
    ),
    child: Center(
      child: AceIcon(
        AceIconType.disc,
        size: size * 0.34,
        color: Colors.white24,
      ),
    ),
  );
}
