import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../providers/playback_provider.dart';
import '../providers/window_provider.dart';
import 'ace_icons.dart';
import 'precision_bar.dart';

class DesktopMiniWidget extends ConsumerWidget {
  const DesktopMiniWidget({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(playbackProvider);
    final playback = ref.read(playbackProvider.notifier);
    final windows = ref.read(windowProvider.notifier);
    final track = state.currentTrack;
    final accent = Theme.of(context).colorScheme.primary;
    const fallback = ColoredBox(
      color: Color(0xFF1A202B),
      child: Center(
        child: AceIcon(AceIconType.disc, size: 20, color: Colors.white38),
      ),
    );
    return Material(
      color: const Color(0xF50F131B),
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xF7141924), Color(0xF50C1017)],
          ),
          border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
        ),
        child: Stack(
          children: [
            // Left hairline telemetry edge indicating active playback.
            Positioned(
              top: 2,
              bottom: 0,
              left: 0,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                width: 2,
                color: state.isPlaying
                    ? accent.withValues(alpha: 0.90)
                    : Colors.white.withValues(alpha: 0.16),
              ),
            ),
            Positioned.fill(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(9, 6, 8, 2),
                child: Row(
                  children: [
                    Expanded(
                      child: MouseRegion(
                        cursor: SystemMouseCursors.grab,
                        child: GestureDetector(
                          key: const ValueKey('mini-drag'),
                          behavior: HitTestBehavior.opaque,
                          onPanStart: (_) => windows.startMiniDrag(),
                          child: Row(
                            children: [
                              // Subtle vertical grip cue for dragging on desktop.
                              SizedBox(
                                width: 5,
                                height: 22,
                                child: Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Container(
                                      width: 1,
                                      height: 18,
                                      color: Colors.white.withValues(
                                        alpha: 0.16,
                                      ),
                                    ),
                                    Container(
                                      width: 1,
                                      height: 18,
                                      color: Colors.white.withValues(
                                        alpha: 0.16,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 6),
                              Container(
                                width: 44,
                                height: 44,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(4),
                                  border: Border.all(
                                    color: Colors.white.withValues(alpha: 0.16),
                                  ),
                                ),
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(3),
                                  child: track?.coverCachePath == null
                                      ? fallback
                                      : Image.file(
                                          File(track!.coverCachePath!),
                                          fit: BoxFit.cover,
                                          gaplessPlayback: true,
                                          errorBuilder: (_, _, _) => fallback,
                                        ),
                                ),
                              ),
                              const SizedBox(width: 8),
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
                                        fontWeight: FontWeight.w600,
                                        letterSpacing: 0.2,
                                        color: Color(0xFFF6F4EE),
                                      ),
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      track?.artist ?? 'ACE MUSIC',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: Colors.white.withValues(
                                          alpha: 0.56,
                                        ),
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
                      onPressed: track == null
                          ? null
                          : playback.togglePlayPause,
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
                      color: Colors.white12,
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
                      onPressed: windows.forceClose,
                    ),
                  ],
                ),
              ),
            ),
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: PrecisionBar(
                key: const ValueKey('mini-progress'),
                height: 8,
                trackHeight: 2.0,
                hoverTrackHeight: 4.0,
                showNeedle: false,
                value: state.position.inMilliseconds.toDouble(),
                max: state.duration.inMilliseconds.toDouble(),
                onChanged: track == null
                    ? null
                    : (value) =>
                          playback.seek(Duration(milliseconds: value.round())),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
