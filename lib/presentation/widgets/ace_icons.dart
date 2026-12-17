import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

enum AceIconType {
  play,
  pause,
  prevTrack,
  nextTrack,
  modeSequence,
  modeRepeatAll,
  modeRepeatOne,
  modeShuffle,
  volumeHigh,
  volumeMuted,
  library,
  playlist,
  addToPlaylist,
  folder,
  lyrics,
  wallpaper,
  dsp,
  pureStage,
  fullscreen,
  fullscreenExit,
  minimize,
  maximize,
  restore,
  close,
  importFile,
  unbind,
  back,
  crispWallpaper,
  hudToggle,
  rescan,
  addFolder,
  disc,
  search,
  sort,
}

/// Crisp, architectural hairline geometric vector icon set inspired by
/// Rhine-Music-Database & Folia (zero chunky Material icon blobs).
class AceIcon extends StatelessWidget {
  const AceIcon(
    this.type, {
    super.key,
    this.size = 18,
    this.color,
    this.strokeWidth = 1.45,
  });

  final AceIconType type;
  final double size;
  final Color? color;
  final double strokeWidth;

  @override
  Widget build(BuildContext context) {
    final resolved =
        color ?? IconTheme.of(context).color ?? const Color(0xFFE8E6E1);
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _AceIconPainter(
          type: type,
          color: resolved,
          strokeWidth: strokeWidth,
        ),
      ),
    );
  }
}

class _AceIconPainter extends CustomPainter {
  const _AceIconPainter({
    required this.type,
    required this.color,
    required this.strokeWidth,
  });

  final AceIconType type;
  final Color color;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final s = math.min(w, h);
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..isAntiAlias = true;
    final fill = Paint()
      ..color = color
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;

    switch (type) {
      case AceIconType.play:
        final path = Path()
          ..moveTo(w * 0.30, h * 0.20)
          ..lineTo(w * 0.80, h * 0.50)
          ..lineTo(w * 0.30, h * 0.80)
          ..close();
        canvas.drawPath(path, fill);

      case AceIconType.pause:
        final barW = math.max(2.0, w * 0.13);
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(w * 0.28, h * 0.22, barW, h * 0.56),
            const Radius.circular(1),
          ),
          fill,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(w * 0.72 - barW, h * 0.22, barW, h * 0.56),
            const Radius.circular(1),
          ),
          fill,
        );

      case AceIconType.prevTrack:
        // Rhine hairline |<
        canvas.drawLine(
          Offset(w * 0.22, h * 0.22),
          Offset(w * 0.22, h * 0.78),
          stroke,
        );
        final path = Path()
          ..moveTo(w * 0.76, h * 0.22)
          ..lineTo(w * 0.34, h * 0.50)
          ..lineTo(w * 0.76, h * 0.78)
          ..close();
        canvas.drawPath(path, stroke);

      case AceIconType.nextTrack:
        // Rhine hairline >|
        canvas.drawLine(
          Offset(w * 0.78, h * 0.22),
          Offset(w * 0.78, h * 0.78),
          stroke,
        );
        final path = Path()
          ..moveTo(w * 0.24, h * 0.22)
          ..lineTo(w * 0.66, h * 0.50)
          ..lineTo(w * 0.24, h * 0.78)
          ..close();
        canvas.drawPath(path, stroke);

      case AceIconType.modeSequence:
        canvas.drawLine(
          Offset(w * 0.16, h * 0.50),
          Offset(w * 0.82, h * 0.50),
          stroke,
        );
        final head = Path()
          ..moveTo(w * 0.64, h * 0.32)
          ..lineTo(w * 0.82, h * 0.50)
          ..lineTo(w * 0.64, h * 0.68);
        canvas.drawPath(head, stroke);

      case AceIconType.modeRepeatAll:
        final top = Path()
          ..moveTo(w * 0.18, h * 0.42)
          ..lineTo(w * 0.18, h * 0.30)
          ..lineTo(w * 0.78, h * 0.30);
        canvas.drawPath(top, stroke);
        canvas.drawPath(
          Path()
            ..moveTo(w * 0.67, h * 0.19)
            ..lineTo(w * 0.80, h * 0.30)
            ..lineTo(w * 0.67, h * 0.41),
          stroke,
        );
        final bottom = Path()
          ..moveTo(w * 0.82, h * 0.58)
          ..lineTo(w * 0.82, h * 0.70)
          ..lineTo(w * 0.22, h * 0.70);
        canvas.drawPath(bottom, stroke);
        canvas.drawPath(
          Path()
            ..moveTo(w * 0.33, h * 0.59)
            ..lineTo(w * 0.20, h * 0.70)
            ..lineTo(w * 0.33, h * 0.81),
          stroke,
        );

      case AceIconType.modeRepeatOne:
        final top = Path()
          ..moveTo(w * 0.18, h * 0.42)
          ..lineTo(w * 0.18, h * 0.30)
          ..lineTo(w * 0.78, h * 0.30);
        canvas.drawPath(top, stroke);
        canvas.drawPath(
          Path()
            ..moveTo(w * 0.67, h * 0.20)
            ..lineTo(w * 0.80, h * 0.30)
            ..lineTo(w * 0.67, h * 0.40),
          stroke,
        );
        final bottom = Path()
          ..moveTo(w * 0.82, h * 0.58)
          ..lineTo(w * 0.82, h * 0.70)
          ..lineTo(w * 0.22, h * 0.70);
        canvas.drawPath(bottom, stroke);
        canvas.drawPath(
          Path()
            ..moveTo(w * 0.33, h * 0.60)
            ..lineTo(w * 0.20, h * 0.70)
            ..lineTo(w * 0.33, h * 0.80),
          stroke,
        );
        // Tiny crisp "1"
        canvas.drawLine(
          Offset(w * 0.50, h * 0.41),
          Offset(w * 0.50, h * 0.59),
          stroke,
        );
        canvas.drawLine(
          Offset(w * 0.45, h * 0.45),
          Offset(w * 0.50, h * 0.41),
          stroke,
        );

      case AceIconType.modeShuffle:
        // Rhine crisp diagonal crossing arrows
        canvas.drawPath(
          Path()
            ..moveTo(w * 0.16, h * 0.28)
            ..lineTo(w * 0.36, h * 0.28)
            ..lineTo(w * 0.64, h * 0.72)
            ..lineTo(w * 0.84, h * 0.72),
          stroke,
        );
        canvas.drawPath(
          Path()
            ..moveTo(w * 0.16, h * 0.72)
            ..lineTo(w * 0.36, h * 0.72)
            ..lineTo(w * 0.64, h * 0.28)
            ..lineTo(w * 0.84, h * 0.28),
          stroke,
        );
        canvas.drawPath(
          Path()
            ..moveTo(w * 0.73, h * 0.18)
            ..lineTo(w * 0.84, h * 0.28)
            ..lineTo(w * 0.73, h * 0.38),
          stroke,
        );
        canvas.drawPath(
          Path()
            ..moveTo(w * 0.73, h * 0.62)
            ..lineTo(w * 0.84, h * 0.72)
            ..lineTo(w * 0.73, h * 0.82),
          stroke,
        );

      case AceIconType.volumeHigh:
        final speaker = Path()
          ..moveTo(w * 0.18, h * 0.40)
          ..lineTo(w * 0.36, h * 0.40)
          ..lineTo(w * 0.54, h * 0.24)
          ..lineTo(w * 0.54, h * 0.76)
          ..lineTo(w * 0.36, h * 0.60)
          ..lineTo(w * 0.18, h * 0.60)
          ..close();
        canvas.drawPath(speaker, stroke);
        canvas.drawArc(
          Rect.fromCenter(
            center: Offset(w * 0.54, h * 0.50),
            width: s * 0.34,
            height: s * 0.34,
          ),
          -math.pi / 3.5,
          math.pi / 1.75,
          false,
          stroke,
        );
        canvas.drawArc(
          Rect.fromCenter(
            center: Offset(w * 0.54, h * 0.50),
            width: s * 0.58,
            height: s * 0.58,
          ),
          -math.pi / 3.2,
          math.pi / 1.6,
          false,
          stroke,
        );

      case AceIconType.volumeMuted:
        final speaker = Path()
          ..moveTo(w * 0.16, h * 0.40)
          ..lineTo(w * 0.34, h * 0.40)
          ..lineTo(w * 0.52, h * 0.24)
          ..lineTo(w * 0.52, h * 0.76)
          ..lineTo(w * 0.34, h * 0.60)
          ..lineTo(w * 0.16, h * 0.60)
          ..close();
        canvas.drawPath(speaker, stroke);
        canvas.drawLine(
          Offset(w * 0.66, h * 0.38),
          Offset(w * 0.86, h * 0.62),
          stroke,
        );
        canvas.drawLine(
          Offset(w * 0.86, h * 0.38),
          Offset(w * 0.66, h * 0.62),
          stroke,
        );

      case AceIconType.library:
        // Stacked archive rails (Rhine shelf motif)
        canvas.drawLine(
          Offset(w * 0.18, h * 0.26),
          Offset(w * 0.82, h * 0.26),
          stroke,
        );
        canvas.drawLine(
          Offset(w * 0.18, h * 0.50),
          Offset(w * 0.82, h * 0.50),
          stroke,
        );
        canvas.drawLine(
          Offset(w * 0.18, h * 0.74),
          Offset(w * 0.62, h * 0.74),
          stroke,
        );
        canvas.drawCircle(Offset(w * 0.78, h * 0.74), s * 0.06, fill);

      case AceIconType.folder:
        final path = Path()
          ..moveTo(w * 0.15, h * 0.28)
          ..lineTo(w * 0.42, h * 0.28)
          ..lineTo(w * 0.50, h * 0.37)
          ..lineTo(w * 0.85, h * 0.37)
          ..lineTo(w * 0.85, h * 0.76)
          ..lineTo(w * 0.15, h * 0.76)
          ..close();
        canvas.drawPath(path, stroke);

      case AceIconType.lyrics:
        // Floating kinetic lyric lines motif
        canvas.drawLine(
          Offset(w * 0.18, h * 0.28),
          Offset(w * 0.60, h * 0.28),
          stroke..color = color.withValues(alpha: 0.55),
        );
        stroke.color = color;
        canvas.drawLine(
          Offset(w * 0.18, h * 0.50),
          Offset(w * 0.82, h * 0.50),
          stroke..strokeWidth = strokeWidth * 1.3,
        );
        stroke.strokeWidth = strokeWidth;
        canvas.drawLine(
          Offset(w * 0.18, h * 0.72),
          Offset(w * 0.68, h * 0.72),
          stroke..color = color.withValues(alpha: 0.55),
        );

      case AceIconType.wallpaper:
        canvas.drawRect(
          Rect.fromLTWH(w * 0.16, h * 0.20, w * 0.68, h * 0.60),
          stroke,
        );
        canvas.drawPath(
          Path()
            ..moveTo(w * 0.18, h * 0.68)
            ..lineTo(w * 0.42, h * 0.46)
            ..lineTo(w * 0.58, h * 0.60)
            ..lineTo(w * 0.70, h * 0.50)
            ..lineTo(w * 0.83, h * 0.64),
          stroke,
        );
        canvas.drawCircle(Offset(w * 0.64, h * 0.35), s * 0.055, fill);

      case AceIconType.dsp:
        // Precision 3-rail fader sliders (Folia / Rhine equalizer motif)
        for (final entry in [(0.24, 0.36), (0.50, 0.64), (0.76, 0.42)]) {
          final x = w * entry.$1;
          final cy = h * entry.$2;
          canvas.drawLine(
            Offset(x, h * 0.18),
            Offset(x, cy - s * 0.10),
            stroke,
          );
          canvas.drawLine(
            Offset(x, cy + s * 0.10),
            Offset(x, h * 0.82),
            stroke,
          );
          canvas.drawCircle(Offset(x, cy), s * 0.09, stroke);
        }

      case AceIconType.pureStage:
        // Folia diagonal expand-to-stage frame
        canvas.drawPath(
          Path()
            ..moveTo(w * 0.56, h * 0.20)
            ..lineTo(w * 0.80, h * 0.20)
            ..lineTo(w * 0.80, h * 0.44),
          stroke,
        );
        canvas.drawLine(
          Offset(w * 0.80, h * 0.20),
          Offset(w * 0.54, h * 0.46),
          stroke,
        );
        canvas.drawPath(
          Path()
            ..moveTo(w * 0.44, h * 0.80)
            ..lineTo(w * 0.20, h * 0.80)
            ..lineTo(w * 0.20, h * 0.56),
          stroke,
        );
        canvas.drawLine(
          Offset(w * 0.20, h * 0.80),
          Offset(w * 0.46, h * 0.54),
          stroke,
        );

      case AceIconType.fullscreen:
        // Clean corner brackets
        for (final corner in [
          [Offset(0.18, 0.38), Offset(0.18, 0.18), Offset(0.38, 0.18)],
          [Offset(0.62, 0.18), Offset(0.82, 0.18), Offset(0.82, 0.38)],
          [Offset(0.82, 0.62), Offset(0.82, 0.82), Offset(0.62, 0.82)],
          [Offset(0.38, 0.82), Offset(0.18, 0.82), Offset(0.18, 0.62)],
        ]) {
          canvas.drawPath(
            Path()
              ..moveTo(w * corner[0].dx, h * corner[0].dy)
              ..lineTo(w * corner[1].dx, h * corner[1].dy)
              ..lineTo(w * corner[2].dx, h * corner[2].dy),
            stroke,
          );
        }

      case AceIconType.fullscreenExit:
        for (final corner in [
          [Offset(0.38, 0.18), Offset(0.38, 0.38), Offset(0.18, 0.38)],
          [Offset(0.62, 0.18), Offset(0.62, 0.38), Offset(0.82, 0.38)],
          [Offset(0.82, 0.62), Offset(0.62, 0.62), Offset(0.62, 0.82)],
          [Offset(0.18, 0.62), Offset(0.38, 0.62), Offset(0.38, 0.82)],
        ]) {
          canvas.drawPath(
            Path()
              ..moveTo(w * corner[0].dx, h * corner[0].dy)
              ..lineTo(w * corner[1].dx, h * corner[1].dy)
              ..lineTo(w * corner[2].dx, h * corner[2].dy),
            stroke,
          );
        }

      case AceIconType.minimize:
        canvas.drawLine(
          Offset(w * 0.22, h * 0.54),
          Offset(w * 0.78, h * 0.54),
          stroke,
        );

      case AceIconType.maximize:
        canvas.drawRect(
          Rect.fromLTWH(w * 0.22, h * 0.22, w * 0.56, h * 0.56),
          stroke,
        );

      case AceIconType.restore:
        canvas.drawRect(
          Rect.fromLTWH(w * 0.20, h * 0.32, w * 0.48, h * 0.48),
          stroke,
        );
        canvas.drawPath(
          Path()
            ..moveTo(w * 0.32, h * 0.32)
            ..lineTo(w * 0.32, h * 0.20)
            ..lineTo(w * 0.80, h * 0.20)
            ..lineTo(w * 0.80, h * 0.68)
            ..lineTo(w * 0.68, h * 0.68),
          stroke,
        );

      case AceIconType.close:
        canvas.drawLine(
          Offset(w * 0.24, h * 0.24),
          Offset(w * 0.76, h * 0.76),
          stroke,
        );
        canvas.drawLine(
          Offset(w * 0.76, h * 0.24),
          Offset(w * 0.24, h * 0.76),
          stroke,
        );

      case AceIconType.importFile:
        canvas.drawPath(
          Path()
            ..moveTo(w * 0.24, h * 0.16)
            ..lineTo(w * 0.60, h * 0.16)
            ..lineTo(w * 0.78, h * 0.34)
            ..lineTo(w * 0.78, h * 0.84)
            ..lineTo(w * 0.24, h * 0.84)
            ..close(),
          stroke,
        );
        canvas.drawLine(
          Offset(w * 0.50, h * 0.42),
          Offset(w * 0.50, h * 0.68),
          stroke,
        );
        canvas.drawLine(
          Offset(w * 0.38, h * 0.55),
          Offset(w * 0.62, h * 0.55),
          stroke,
        );

      case AceIconType.unbind:
        canvas.drawLine(
          Offset(w * 0.22, h * 0.22),
          Offset(w * 0.78, h * 0.78),
          stroke,
        );
        canvas.drawArc(
          Rect.fromLTWH(w * 0.18, h * 0.44, w * 0.32, h * 0.32),
          math.pi * 0.5,
          math.pi,
          false,
          stroke,
        );
        canvas.drawArc(
          Rect.fromLTWH(w * 0.50, h * 0.24, w * 0.32, h * 0.32),
          -math.pi * 0.5,
          math.pi,
          false,
          stroke,
        );

      case AceIconType.back:
        canvas.drawLine(
          Offset(w * 0.82, h * 0.50),
          Offset(w * 0.20, h * 0.50),
          stroke,
        );
        canvas.drawPath(
          Path()
            ..moveTo(w * 0.42, h * 0.28)
            ..lineTo(w * 0.20, h * 0.50)
            ..lineTo(w * 0.42, h * 0.72),
          stroke,
        );

      case AceIconType.crispWallpaper:
        // Diamond lens reticle for crisp wallpaper mode
        canvas.drawPath(
          Path()
            ..moveTo(w * 0.50, h * 0.14)
            ..lineTo(w * 0.86, h * 0.50)
            ..lineTo(w * 0.50, h * 0.86)
            ..lineTo(w * 0.14, h * 0.50)
            ..close(),
          stroke,
        );
        canvas.drawCircle(Offset(w * 0.50, h * 0.50), s * 0.11, fill);

      case AceIconType.hudToggle:
        canvas.drawArc(
          Rect.fromLTWH(w * 0.12, h * 0.26, w * 0.76, h * 0.48),
          math.pi,
          math.pi,
          false,
          stroke,
        );
        canvas.drawArc(
          Rect.fromLTWH(w * 0.12, h * 0.26, w * 0.76, h * 0.48),
          0,
          math.pi,
          false,
          stroke,
        );
        canvas.drawCircle(Offset(w * 0.50, h * 0.50), s * 0.11, stroke);

      case AceIconType.rescan:
        canvas.drawArc(
          Rect.fromLTWH(w * 0.20, h * 0.20, w * 0.60, h * 0.60),
          -math.pi * 0.7,
          math.pi * 1.55,
          false,
          stroke,
        );
        canvas.drawPath(
          Path()
            ..moveTo(w * 0.66, h * 0.16)
            ..lineTo(w * 0.76, h * 0.30)
            ..lineTo(w * 0.60, h * 0.32),
          stroke,
        );

      case AceIconType.addFolder:
        canvas.drawLine(
          Offset(w * 0.50, h * 0.20),
          Offset(w * 0.50, h * 0.80),
          stroke,
        );
        canvas.drawLine(
          Offset(w * 0.20, h * 0.50),
          Offset(w * 0.80, h * 0.50),
          stroke,
        );

      case AceIconType.disc:
        canvas.drawCircle(Offset(w * 0.50, h * 0.50), s * 0.36, stroke);
        canvas.drawCircle(Offset(w * 0.50, h * 0.50), s * 0.11, stroke);
        canvas.drawArc(
          Rect.fromCenter(
            center: Offset(w * 0.50, h * 0.50),
            width: s * 0.48,
            height: s * 0.48,
          ),
          -math.pi * 0.8,
          math.pi * 0.45,
          false,
          stroke..color = color.withValues(alpha: 0.45),
        );

      case AceIconType.search:
        canvas.drawCircle(Offset(w * 0.44, h * 0.44), s * 0.27, stroke);
        canvas.drawLine(
          Offset(w * 0.64, h * 0.64),
          Offset(w * 0.84, h * 0.84),
          stroke,
        );

      case AceIconType.playlist:
      case AceIconType.addToPlaylist:
        for (final y in [0.24, 0.46, 0.68]) {
          canvas.drawLine(
            Offset(w * 0.16, h * y),
            Offset(w * 0.62, h * y),
            stroke,
          );
        }
        if (type == AceIconType.addToPlaylist) {
          canvas.drawLine(
            Offset(w * 0.78, h * 0.50),
            Offset(w * 0.78, h * 0.86),
            stroke,
          );
          canvas.drawLine(
            Offset(w * 0.62, h * 0.68),
            Offset(w * 0.94, h * 0.68),
            stroke,
          );
        } else {
          canvas.drawCircle(Offset(w * 0.80, h * 0.68), s * 0.09, stroke);
          canvas.drawLine(
            Offset(w * 0.89, h * 0.68),
            Offset(w * 0.89, h * 0.28),
            stroke,
          );
        }
      case AceIconType.sort:
        canvas.drawLine(
          Offset(w * 0.18, h * 0.28),
          Offset(w * 0.82, h * 0.28),
          stroke,
        );
        canvas.drawLine(
          Offset(w * 0.18, h * 0.50),
          Offset(w * 0.64, h * 0.50),
          stroke,
        );
        canvas.drawLine(
          Offset(w * 0.18, h * 0.72),
          Offset(w * 0.46, h * 0.72),
          stroke,
        );
    }
  }

  @override
  bool shouldRepaint(covariant _AceIconPainter oldDelegate) =>
      oldDelegate.type != type ||
      oldDelegate.color != color ||
      oldDelegate.strokeWidth != strokeWidth;
}

/// Sleek Rhine × Folia architectural hover button (subtle square/sharp corners,
/// hairline highlight on active/hover, crisp vector glyph).
class AceIconButton extends StatefulWidget {
  const AceIconButton({
    super.key,
    required this.icon,
    required this.onPressed,
    this.tooltip,
    this.size = 34,
    this.iconSize = 17,
    this.active = false,
    this.dangerHover = false,
    this.primaryFilled = false,
    this.outlined = false,
  });

  final AceIconType icon;
  final VoidCallback? onPressed;
  final String? tooltip;
  final double size;
  final double iconSize;
  final bool active;
  final bool dangerHover;
  final bool primaryFilled;
  final bool outlined;

  @override
  State<AceIconButton> createState() => _AceIconButtonState();
}

class _AceIconButtonState extends State<AceIconButton> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onPressed != null;
    final accent = Theme.of(context).colorScheme.primary;

    Color bg;
    Color fg;
    Color border = Colors.transparent;

    if (widget.primaryFilled) {
      // Iconic Rhine Lab warm-ivory square Play/Pause button
      bg = enabled
          ? (_hovered ? Colors.white : const Color(0xFFF2EFE9))
          : Colors.white24;
      fg = const Color(0xFF10141B);
    } else if (widget.dangerHover && _hovered && enabled) {
      bg = const Color(0xFFD64545).withValues(alpha: 0.85);
      fg = Colors.white;
    } else if (widget.active) {
      bg = accent.withValues(alpha: _hovered ? 0.24 : 0.16);
      fg = accent;
      border = accent.withValues(alpha: 0.40);
    } else {
      bg = _hovered && enabled
          ? Colors.white.withValues(alpha: 0.10)
          : (widget.outlined
                ? Colors.white.withValues(alpha: 0.04)
                : Colors.transparent);
      fg = enabled
          ? (_hovered ? Colors.white : const Color(0xFFDAD8D2))
          : Colors.white30;
      if (_hovered && enabled) {
        border = Colors.white.withValues(alpha: 0.20);
      } else if (widget.outlined) {
        border = Colors.white.withValues(alpha: 0.16);
      }
    }

    Widget button = MouseRegion(
      cursor: enabled ? SystemMouseCursors.click : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: widget.onPressed,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          width: widget.size,
          height: widget.size,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: border),
          ),
          child: AceIcon(widget.icon, size: widget.iconSize, color: fg),
        ),
      ),
    );

    if (widget.tooltip != null) {
      button = Tooltip(message: widget.tooltip!, child: button);
    }
    return button;
  }
}
