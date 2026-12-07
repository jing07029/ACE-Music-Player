import 'dart:io';
import 'dart:ui';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/models/wallpaper_config.dart';
import '../providers/wallpaper_provider.dart';
import '../providers/playback_provider.dart';

class WallpaperBackdrop extends ConsumerWidget {
  const WallpaperBackdrop({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(wallpaperProvider);
    final config = state.config;
    final cover = ref.watch(
      playbackProvider.select((s) => s.currentTrack?.coverCachePath),
    );
    final path = switch (config.mode) {
      WallpaperMode.customImage => config.imagePath,
      WallpaperMode.currentCoverBlur => cover,
      WallpaperMode.defaultGradient => null,
    };
    final accent = Color(state.effectiveAccentColorValue);
    Widget gradient() => DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.lerp(const Color(0xFF131B30), accent, 0.22)!,
            const Color(0xFF101522),
            Color.lerp(const Color(0xFF20172D), accent, 0.12)!,
          ],
        ),
      ),
    );
    Widget base = AnimatedSwitcher(
      duration: const Duration(milliseconds: 500),
      layoutBuilder: (current, previous) =>
          Stack(fit: StackFit.expand, children: [...previous, ?current]),
      child: path == null
          ? KeyedSubtree(
              key: ValueKey('gradient-${accent.toARGB32()}'),
              child: gradient(),
            )
          : Image.file(
              File(path),
              key: ValueKey(path),
              fit: BoxFit.cover,
              gaplessPlayback: true,
              errorBuilder: (_, error, stack) => gradient(),
            ),
    );
    if (config.blurSigma > 0.1) {
      base = ImageFiltered(
        imageFilter: ImageFilter.blur(
          sigmaX: config.blurSigma,
          sigmaY: config.blurSigma,
          tileMode: TileMode.clamp,
        ),
        child: base,
      );
    }
    return Stack(
      fit: StackFit.expand,
      children: [
        Positioned.fill(
          child: RepaintBoundary(child: ClipRect(child: base)),
        ),
        Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Colors.black.withValues(alpha: config.scrimOpacity),
                  Colors.black.withValues(alpha: config.scrimOpacity * 0.85),
                  Colors.black.withValues(alpha: config.scrimOpacity),
                ],
              ),
            ),
          ),
        ),
        child,
      ],
    );
  }
}
