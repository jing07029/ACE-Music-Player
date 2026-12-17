import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/utils/duration_formatter.dart';
import '../../domain/models/playback_mode.dart';
import '../providers/audio_effect_provider.dart';
import '../providers/playback_provider.dart';
import '../providers/window_provider.dart';
import 'ace_icons.dart';
import 'audio_spectrum_bars.dart';
import 'glass_panel.dart';
import 'precision_bar.dart';
import 'volume_control.dart';

/// Rhine-Music-Database inspired architectural playback dock:
/// full-width razor-thin precision progress track along the top edge,
/// crisp hairline vector transport controls, high-contrast square play button,
/// and non-nested interactive regions.
class PlaybackBar extends ConsumerStatefulWidget {
  const PlaybackBar({super.key, this.onOpenLyrics, this.onOpenPureStage});

  final VoidCallback? onOpenLyrics, onOpenPureStage;

  @override
  ConsumerState<PlaybackBar> createState() => _PlaybackBarState();
}

class _PlaybackBarState extends ConsumerState<PlaybackBar> {
  double? _dragPosition;
  String? _scrubTrackId;

  AceIconType _modeIcon(PlaybackMode mode) => switch (mode) {
    PlaybackMode.sequence => AceIconType.modeSequence,
    PlaybackMode.repeatAll => AceIconType.modeRepeatAll,
    PlaybackMode.repeatOne => AceIconType.modeRepeatOne,
    PlaybackMode.shuffle => AceIconType.modeShuffle,
  };

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(
      playbackProvider.select(
        (s) => (
          currentTrack: s.currentTrack,
          isPlaying: s.isPlaying,
          duration: s.duration,
          mode: s.mode,
          volume: s.volume,
          isMuted: s.isMuted,
          errorMessage: s.errorMessage,
        ),
      ),
    );
    final notifier = ref.read(playbackProvider.notifier);
    final volumeLocked = ref.watch(
      audioEffectProvider.select((s) => s.isVolumeLocked),
    );
    final dspEnabled = ref.watch(
      audioEffectProvider.select(
        (s) => s.config.enabled && !s.effectiveExclusiveActive,
      ),
    );
    final track = state.currentTrack;
    final accent = Theme.of(context).colorScheme.primary;
    ref.listen(playbackProvider.select((s) => s.currentTrack?.id), (_, _) {
      _scrubTrackId = null;
      _dragPosition = null;
    });
    final maximum = state.duration.inMilliseconds.clamp(0, 1 << 53).toDouble();
    double displayPosition(Duration position) =>
        (_dragPosition ?? position.inMilliseconds.toDouble()).clamp(
          0.0,
          maximum,
        );

    Widget coverWidget() {
      const fallback = ColoredBox(
        color: Color(0xFF161C27),
        child: Center(
          child: AceIcon(AceIconType.disc, size: 22, color: Colors.white38),
        ),
      );
      return Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(4),
          border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.40),
              blurRadius: 10,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(3),
          child: track?.coverCachePath == null
              ? fallback
              : Image.file(
                  File(track!.coverCachePath!),
                  cacheWidth: 96,
                  cacheHeight: 96,
                  filterQuality: FilterQuality.medium,
                  fit: BoxFit.cover,
                  gaplessPlayback: true,
                  errorBuilder: (_, _, _) => fallback,
                ),
        ),
      );
    }

    // Track info area — kept strictly non-nested (sibling to Pure Stage button)
    // to keep hit-testing and semantics clean.
    final trackInfo = Expanded(
      child: Tooltip(
        message: '进入纯净听歌模式',
        child: InkWell(
          key: const ValueKey('playback-track-info'),
          onTap: widget.onOpenPureStage ?? widget.onOpenLyrics,
          mouseCursor: SystemMouseCursors.click,
          borderRadius: BorderRadius.circular(5),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 2, horizontal: 4),
            child: Row(
              children: [
                coverWidget(),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              'NOW PLAYING',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 9,
                                fontFamily: 'monospace',
                                letterSpacing: 1.2,
                                color: accent.withValues(alpha: 0.85),
                              ),
                            ),
                          ),
                          if (track != null) ...[
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 4,
                                vertical: 1,
                              ),
                              decoration: BoxDecoration(
                                border: Border.all(
                                  color: accent.withValues(alpha: 0.45),
                                ),
                                borderRadius: BorderRadius.circular(2),
                              ),
                              child: Text(
                                track.format.toUpperCase(),
                                style: TextStyle(
                                  fontSize: 8.5,
                                  fontFamily: 'monospace',
                                  color: accent,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                          if (dspEnabled) ...[
                            const SizedBox(width: 5),
                            Text(
                              'DSP',
                              style: TextStyle(
                                fontSize: 8.5,
                                fontFamily: 'monospace',
                                letterSpacing: 0.8,
                                color: Colors.white.withValues(alpha: 0.65),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        track?.title ?? '暂无播放曲目',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFFF4F2EC),
                        ),
                      ),
                      if (track != null)
                        Text(
                          track.artist,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.55),
                            fontSize: 11.5,
                          ),
                        ),
                    ],
                  ),
                ),
                if (state.isPlaying) ...[
                  const SizedBox(width: 8),
                  Consumer(
                    builder: (context, ref, _) => AudioSpectrumBars(
                      isPlaying: true,
                      positionMs: ref
                          .watch(playbackProvider.select((s) => s.position))
                          .inMilliseconds,
                      seedKey: track?.id ?? '',
                      barCount: 5,
                      height: 14,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );

    final transport = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        RepaintBoundary(
          child: Consumer(
            builder: (context, ref, _) {
              final seconds = ref.watch(
                playbackProvider.select(
                  (s) => displayPosition(s.position).toInt() ~/ 1000,
                ),
              );
              return Text(
                formatDuration(seconds * 1000),
                style: TextStyle(
                  fontSize: 11,
                  fontFamily: 'monospace',
                  color: Colors.white.withValues(alpha: 0.65),
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              );
            },
          ),
        ),
        const SizedBox(width: 14),
        AceIconButton(
          icon: AceIconType.prevTrack,
          tooltip: '上一首',
          size: 32,
          iconSize: 16,
          onPressed: track == null ? null : notifier.previous,
        ),
        const SizedBox(width: 8),
        AceIconButton(
          icon: state.isPlaying ? AceIconType.pause : AceIconType.play,
          tooltip: state.isPlaying ? '暂停' : '播放',
          size: 36,
          iconSize: 16,
          primaryFilled: true,
          onPressed: notifier.togglePlayPause,
        ),
        const SizedBox(width: 8),
        AceIconButton(
          icon: AceIconType.nextTrack,
          tooltip: '下一首',
          size: 32,
          iconSize: 16,
          onPressed: track == null ? null : notifier.next,
        ),
        const SizedBox(width: 14),
        Text(
          formatDuration(maximum.toInt()),
          style: TextStyle(
            fontSize: 11,
            fontFamily: 'monospace',
            color: Colors.white.withValues(alpha: 0.45),
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );

    final modeAndStage = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (ref.watch(desktopWindowControllerProvider).supportsDesktopMini)
          AceIconButton(
            icon: AceIconType.restore,
            tooltip: '切换桌面悬浮窗',
            size: 32,
            iconSize: 14,
            onPressed: ref.read(windowProvider.notifier).enterDesktopMiniMode,
          ),
        AceIconButton(
          icon: AceIconType.pureStage,
          tooltip: '纯净听歌模式',
          size: 32,
          iconSize: 16,
          onPressed: widget.onOpenPureStage,
        ),
        const SizedBox(width: 4),
        AceIconButton(
          icon: _modeIcon(state.mode),
          tooltip: state.mode.displayName,
          size: 32,
          iconSize: 16,
          active:
              state.mode == PlaybackMode.shuffle ||
              state.mode == PlaybackMode.repeatOne,
          onPressed: notifier.cycleMode,
        ),
      ],
    );

    Widget volumeControl(double width) => SizedBox(
      width: width,
      child: VolumeWheelRegion(
        onStep: (delta) {
          if (!volumeLocked) notifier.adjustVolume(delta);
        },
        child: Row(
          children: [
            AceIconButton(
              icon: state.isMuted || state.volume == 0
                  ? AceIconType.volumeMuted
                  : AceIconType.volumeHigh,
              tooltip: state.isMuted ? '取消静音' : '静音',
              size: 30,
              iconSize: 15,
              onPressed: notifier.toggleMute,
            ),
            const SizedBox(width: 6),
            Expanded(
              child: VolumeSlider(
                sliderKey: const ValueKey('playback-volume'),
                volume: state.volume,
                muted: state.isMuted,
                locked: volumeLocked,
                onChanged: notifier.setVolume,
                showOutputLabel: true,
              ),
            ),
          ],
        ),
      ),
    );

    final desktop = ref.watch(desktopWindowControllerProvider).isDesktop;
    return RepaintBoundary(
      child: GlassPanel(
        borderRadius: BorderRadius.all(Radius.circular(desktop ? 8 : 14)),
        blurSigma: 16,
        tintOpacity: 0.72,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final wide = constraints.maxWidth >= 800;
            final mobileDock = !desktop && constraints.maxWidth < 600;
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Signature Rhine × Folia full-bleed hairline progress bar along top edge
                RepaintBoundary(
                  child: Consumer(
                    builder: (context, ref, _) {
                      final position = ref.watch(
                        playbackProvider.select((s) => s.position),
                      );
                      return PrecisionBar(
                        key: const ValueKey('playback-progress'),
                        gestureScope: track?.id,
                        value: displayPosition(position),
                        max: maximum > 0 ? maximum : 1,
                        height: mobileDock ? 6 : 10,
                        trackHeight: 2.0,
                        hoverTrackHeight: 4.5,
                        onChangeStart: track == null || maximum <= 0
                            ? null
                            : (v) => setState(() {
                                _scrubTrackId = track.id;
                                _dragPosition = v;
                              }),
                        onChanged: track == null || maximum <= 0
                            ? null
                            : (v) {
                                if (_scrubTrackId == track.id) {
                                  setState(() => _dragPosition = v);
                                }
                              },
                        onChangeEnd: (v) {
                          final id = _scrubTrackId;
                          if (id != null &&
                              id ==
                                  ref.read(playbackProvider).currentTrack?.id) {
                            notifier.seek(
                              Duration(milliseconds: v.round()),
                              expectedTrackId: id,
                            );
                          }
                          setState(() {
                            _scrubTrackId = null;
                            _dragPosition = null;
                          });
                        },
                      );
                    },
                  ),
                ),
                Padding(
                  padding: mobileDock
                      ? const EdgeInsets.fromLTRB(10, 4, 10, 8)
                      : EdgeInsets.fromLTRB(14, 4, 14, wide ? 10 : 8),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (wide)
                        Row(
                          children: [
                            trackInfo,
                            const SizedBox(width: 16),
                            transport,
                            const SizedBox(width: 18),
                            modeAndStage,
                            const SizedBox(width: 14),
                            Container(
                              width: 1,
                              height: 22,
                              color: Colors.white.withValues(alpha: 0.10),
                            ),
                            const SizedBox(width: 12),
                            volumeControl(148),
                          ],
                        )
                      else if (mobileDock)
                        Row(
                          key: const ValueKey('mobile-mini-dock'),
                          children: [
                            trackInfo,
                            const SizedBox(width: 6),
                            AceIconButton(
                              icon: state.isPlaying
                                  ? AceIconType.pause
                                  : AceIconType.play,
                              tooltip: state.isPlaying ? '暂停' : '播放',
                              size: 36,
                              iconSize: 16,
                              primaryFilled: true,
                              onPressed: notifier.togglePlayPause,
                            ),
                            const SizedBox(width: 4),
                            AceIconButton(
                              icon: AceIconType.nextTrack,
                              tooltip: '下一首',
                              size: 32,
                              iconSize: 15,
                              onPressed: track == null ? null : notifier.next,
                            ),
                          ],
                        )
                      else ...[
                        Row(
                          children: [
                            trackInfo,
                            const SizedBox(width: 6),
                            modeAndStage,
                          ],
                        ),
                        const SizedBox(height: 6),
                        Wrap(
                          alignment: WrapAlignment.center,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 10,
                          runSpacing: 4,
                          children: [transport, volumeControl(124)],
                        ),
                      ],
                      if (state.errorMessage != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                            state.errorMessage!,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.orangeAccent,
                              fontSize: 11.5,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}
