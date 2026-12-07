import 'audio_spectrum_bars.dart';
import '../providers/audio_effect_provider.dart';

import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/utils/duration_formatter.dart';
import '../../domain/models/playback_mode.dart';
import '../providers/playback_provider.dart';
import 'glass_panel.dart';

class PlaybackBar extends ConsumerStatefulWidget {
  const PlaybackBar({super.key, this.onOpenLyrics, this.onOpenPureStage});
  final VoidCallback? onOpenLyrics, onOpenPureStage;
  @override
  ConsumerState<PlaybackBar> createState() => _PlaybackBarState();
}

class _PlaybackBarState extends ConsumerState<PlaybackBar> {
  double? _dragPosition;
  String? _dragTrackId;
  @override
  Widget build(BuildContext context) {
    final state = ref.watch(playbackProvider);
    final notifier = ref.read(playbackProvider.notifier);
    final track = state.currentTrack;
    if (_dragTrackId != track?.id) _dragPosition = null;
    final maximum = state.duration.inMilliseconds.clamp(0, 1 << 53).toDouble();
    final position = (_dragPosition ?? state.position.inMilliseconds.toDouble())
        .clamp(0.0, maximum);
    final fallback = const Icon(Icons.album_outlined, size: 36);
    final info = Tooltip(
      message: '纯净听歌模式',
      child: InkWell(
        key: const ValueKey('playback-track-info'),
        onTap: widget.onOpenPureStage ?? widget.onOpenLyrics,
        mouseCursor: SystemMouseCursors.click,
        borderRadius: BorderRadius.circular(10),
        child: Row(
          children: [
            Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(10),
                boxShadow: const [
                  BoxShadow(
                    color: Colors.black38,
                    blurRadius: 12,
                    offset: Offset(0, 3),
                  ),
                ],
              ),
              width: 40,
              height: 40,
              child: track?.coverCachePath == null
                  ? fallback
                  : ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: Image.file(
                        File(track!.coverCachePath!),
                        fit: BoxFit.cover,
                        errorBuilder: (_, error, stack) => fallback,
                      ),
                    ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    track?.title ?? '暂无播放曲目',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (track != null)
                    Text(
                      track.artist,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white60,
                        fontSize: 12,
                      ),
                    ),
                ],
              ),
            ),
            if (state.isPlaying)
              AudioSpectrumBars(
                isPlaying: true,
                positionMs: state.position.inMilliseconds,
                seedKey: track?.id ?? '',
                barCount: 5,
                height: 14,
              ),
            if (ref.watch(audioEffectProvider).config.enabled)
              const Padding(
                padding: EdgeInsets.only(left: 6),
                child: Text('DSP', style: TextStyle(fontSize: 10)),
              ),
            IconButton(
              tooltip: '纯净听歌模式',
              onPressed: widget.onOpenPureStage,
              icon: const Icon(Icons.headphones_outlined),
            ),
            if (track != null)
              Container(
                margin: const EdgeInsets.only(left: 8),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.primary
                      .withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: Theme.of(context).colorScheme.primary
                        .withValues(alpha: 0.25),
                  ),
                ),
                child: Text(
                  track.format.toUpperCase(),
                  style: const TextStyle(
                    fontSize: 11,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
    final controls = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          tooltip: state.mode.displayName,
          onPressed: notifier.cycleMode,
          icon: Icon(switch (state.mode) {
            PlaybackMode.sequence => Icons.trending_flat,
            PlaybackMode.repeatAll => Icons.repeat,
            PlaybackMode.repeatOne => Icons.repeat_one,
            PlaybackMode.shuffle => Icons.shuffle,
          }),
        ),
        IconButton(
          tooltip: '上一首',
          onPressed: track == null ? null : notifier.previous,
          icon: const Icon(Icons.skip_previous),
        ),
        IconButton.filled(
          tooltip: state.isPlaying ? '暂停' : '播放',
          onPressed: notifier.togglePlayPause,
          icon: Icon(state.isPlaying ? Icons.pause : Icons.play_arrow),
        ),
        IconButton(
          tooltip: '下一首',
          onPressed: track == null ? null : notifier.next,
          icon: const Icon(Icons.skip_next),
        ),
      ],
    );
    final progress = Row(
      children: [
        Text(
          formatDuration(position.toInt()),
          style: const TextStyle(
            fontSize: 11,
            fontFeatures: [FontFeature.tabularFigures()],
          ),
        ),
        Expanded(
          child: Slider(
            key: const ValueKey('playback-progress'),
            value: position,
            max: maximum > 0 ? maximum : 1,
            onChanged: track == null || maximum <= 0
                ? null
                : (value) => setState(() {
                    _dragTrackId = track.id;
                    _dragPosition = value;
                  }),
            onChangeEnd: (value) {
              notifier.seek(Duration(milliseconds: value.round()));
              setState(() => _dragPosition = null);
            },
          ),
        ),
        Text(
          formatDuration(maximum.toInt()),
          style: const TextStyle(
            fontSize: 11,
            fontFeatures: [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
    return GlassPanel(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final wide = constraints.maxWidth >= 800;
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (wide)
                  Row(
                    children: [
                      Expanded(child: info),
                      const SizedBox(width: 16),
                      controls,
                      const SizedBox(width: 16),
                      SizedBox(
                        width: 170,
                        child: Row(
                          children: [
                            IconButton(
                              tooltip: state.isMuted ? '取消静音' : '静音',
                              onPressed: notifier.toggleMute,
                              icon: Icon(
                                state.isMuted || state.volume == 0
                                    ? Icons.volume_off
                                    : Icons.volume_up,
                              ),
                            ),
                            Expanded(
                              child: Slider(
                                key: const ValueKey('playback-volume'),
                                value: state.isMuted ? 0 : state.volume,
                                onChanged: notifier.setVolume,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  )
                else ...[
                  info,
                  controls,
                ],
                progress,
                if (state.errorMessage != null)
                  Text(
                    state.errorMessage!,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.orangeAccent,
                      fontSize: 12,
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
