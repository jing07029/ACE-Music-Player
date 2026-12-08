import 'dart:async';
import 'dart:io';
import 'dart:ui' show FontFeature, ImageFilter;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/utils/duration_formatter.dart';
import '../providers/audio_effect_provider.dart';
import '../providers/playback_provider.dart';
import '../providers/window_provider.dart';
import 'ace_icons.dart';
import 'audio_spectrum_bars.dart';
import 'precision_bar.dart';
import 'volume_control.dart';

class DesktopMiniWidget extends ConsumerStatefulWidget {
  const DesktopMiniWidget({super.key});

  @override
  ConsumerState<DesktopMiniWidget> createState() => _DesktopMiniWidgetState();
}

class _DesktopMiniWidgetState extends ConsumerState<DesktopMiniWidget> {
  Timer? _volumeHintTimer;
  bool _showVolumeHint = false;

  @override
  void dispose() {
    _volumeHintTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(playbackProvider);
    final locked = ref.watch(
      audioEffectProvider.select((s) => s.isVolumeLocked),
    );
    final playback = ref.read(playbackProvider.notifier);
    final windows = ref.read(windowProvider.notifier);
    final track = state.currentTrack;
    final coverPath = track?.coverCachePath;
    final cover = coverPath == null
        ? null
        : ResizeImage(FileImage(File(coverPath)), width: 128);
    final position = state.position.inMilliseconds;
    final duration = state.duration.inMilliseconds;
    final accent = Theme.of(context).colorScheme.primary;
    final radius = BorderRadius.circular(8);
    const fallbackCover = ColoredBox(
      color: Color(0xFF1A202B),
      child: Center(
        child: AceIcon(AceIconType.disc, size: 20, color: Colors.white38),
      ),
    );

    final panel = Material(
      color: const Color(0xFF0E131D),
      child: ClipRRect(
        borderRadius: radius,
        child: Stack(
          fit: StackFit.expand,
          children: [
            const DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [Color(0xFF3E3342), Color(0xFF1A2A44)],
                ),
              ),
            ),
            if (cover != null)
              Transform.scale(
                scale: 1.25,
                child: ImageFiltered(
                  imageFilter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
                  child: Opacity(
                    opacity: 0.72,
                    child: Image(
                      image: cover,
                      fit: BoxFit.cover,
                      gaplessPlayback: true,
                      errorBuilder: (_, _, _) => const SizedBox.shrink(),
                    ),
                  ),
                ),
              ),
            DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: radius,
                border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [Color(0x88101624), Color(0xD20C111C)],
                ),
              ),
            ),
            // Delicate top-edge glass sheen just below the 2px progress bar.
            Positioned(
              top: 2,
              left: 0,
              right: 0,
              height: 1,
              child: ColoredBox(color: Colors.white.withValues(alpha: 0.12)),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 9, 8, 4),
              child: Row(
                children: [
                  Expanded(
                    child: MouseRegion(
                      cursor: SystemMouseCursors.grab,
                      child: GestureDetector(
                        key: const ValueKey('mini-drag'),
                        behavior: HitTestBehavior.opaque,
                        onPanStart: (_) => windows.startMiniDrag(),
                        onDoubleTap: windows.exitDesktopMiniMode,
                        child: Row(
                          children: [
                            Container(
                              width: 46,
                              height: 46,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(6),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.38),
                                    blurRadius: 10,
                                    offset: const Offset(0, 3),
                                  ),
                                ],
                              ),
                              foregroundDecoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.24),
                                ),
                              ),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(6),
                                child: cover == null
                                    ? fallbackCover
                                    : Image(
                                        image: cover,
                                        fit: BoxFit.cover,
                                        gaplessPlayback: true,
                                        errorBuilder: (_, _, _) =>
                                            fallbackCover,
                                      ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    track?.title ?? '暂无播放',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: 0.15,
                                      color: Color(0xFFF8F6F0),
                                      shadows: [
                                        Shadow(
                                          color: Colors.black45,
                                          blurRadius: 4,
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          track?.artist ?? 'ACE MUSIC',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 11,
                                            color: Colors.white.withValues(
                                              alpha: 0.78,
                                            ),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      AudioSpectrumBars(
                                        isPlaying: state.isPlaying,
                                        positionMs: position,
                                        seedKey: track?.id ?? '',
                                        barCount: 6,
                                        height: 10,
                                        color: accent,
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '${formatDuration(position)} / ${formatDuration(duration)}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 9.5,
                                      fontFamily: 'monospace',
                                      color: Colors.white.withValues(
                                        alpha: 0.56,
                                      ),
                                      fontFeatures: const [
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  AceIconButton(
                    icon: AceIconType.prevTrack,
                    size: 26,
                    iconSize: 15,
                    tooltip: '上一首',
                    onPressed: track == null ? null : playback.previous,
                  ),
                  AceIconButton(
                    icon: state.isPlaying
                        ? AceIconType.pause
                        : AceIconType.play,
                    size: 32,
                    primaryFilled: true,
                    tooltip: state.isPlaying ? '暂停' : '播放',
                    onPressed: track == null ? null : playback.togglePlayPause,
                  ),
                  AceIconButton(
                    icon: AceIconType.nextTrack,
                    size: 26,
                    iconSize: 15,
                    tooltip: '下一首',
                    onPressed: track == null ? null : playback.next,
                  ),
                  Container(
                    width: 1,
                    height: 20,
                    margin: const EdgeInsets.symmetric(horizontal: 4),
                    color: Colors.white24,
                  ),
                  AceIconButton(
                    icon: AceIconType.restore,
                    size: 26,
                    iconSize: 14,
                    tooltip: '还原主窗口',
                    onPressed: windows.exitDesktopMiniMode,
                  ),
                  AceIconButton(
                    icon: AceIconType.close,
                    size: 26,
                    iconSize: 14,
                    tooltip: '彻底退出',
                    dangerHover: true,
                    onPressed: windows.close,
                  ),
                ],
              ),
            ),
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: PrecisionBar(
                key: const ValueKey('mini-progress'),
                height: 8,
                showNeedle: false,
                value: position.toDouble(),
                max: duration.toDouble(),
                onChanged: track == null
                    ? null
                    : (value) =>
                          playback.seek(Duration(milliseconds: value.round())),
              ),
            ),
            Positioned(
              bottom: 4,
              left: 12,
              child: IgnorePointer(
                child: AnimatedOpacity(
                  opacity: _showVolumeHint ? 1 : 0,
                  duration: const Duration(milliseconds: 160),
                  child: ExcludeSemantics(
                    excluding: !_showVolumeHint,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: const Color(0xF0192333),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.white24),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        child: Text(
                          locked
                              ? '独占锁定 100%'
                              : (state.isMuted || state.volume == 0
                                    ? '静音'
                                    : '音量 ${(state.volume * 100).round()}%'),
                          style: TextStyle(
                            color: locked
                                ? const Color(0xFFFCD34D)
                                : Colors.white,
                            fontSize: 11,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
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
    );
    return VolumeWheelRegion(
      onStep: (delta) {
        if (!locked) unawaited(playback.adjustVolume(delta));
        _volumeHintTimer?.cancel();
        setState(() => _showVolumeHint = true);
        _volumeHintTimer = Timer(const Duration(milliseconds: 1200), () {
          if (mounted) setState(() => _showVolumeHint = false);
        });
      },
      child: panel,
    );
  }
}
