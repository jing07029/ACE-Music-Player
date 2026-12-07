import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/utils/duration_formatter.dart';
import '../../domain/models/pure_stage_config.dart';
import '../../domain/models/playback_mode.dart';
import '../providers/pure_stage_provider.dart';
import '../providers/playback_provider.dart';
import '../providers/lyric_provider.dart';
import '../providers/audio_effect_provider.dart';
import '../providers/window_provider.dart';
import '../widgets/audio_spectrum_bars.dart';
import '../widgets/wallpaper_backdrop.dart';
import '../widgets/synced_lyrics_view.dart';
import '../widgets/glass_panel.dart';
import 'lyrics_page.dart';

class PureListeningPage extends ConsumerStatefulWidget {
  const PureListeningPage({super.key, this.pickLyricFile});
  final Future<String?> Function()? pickLyricFile;
  @override
  ConsumerState<PureListeningPage> createState() => _PureListeningPageState();
}

class _PureListeningPageState extends ConsumerState<PureListeningPage> {
  Timer? _hideTimer;
  bool _hudVisible = true;
  final Set<int> _pointers = {};
  double? _dragPosition;
  String? _dragTrackId;
  double _vinylTurns = 0;
  @override
  void initState() {
    super.initState();
    _armTimer();
  }

  void _armTimer() {
    _hideTimer?.cancel();
    if (!ref.read(pureStageProvider).config.autoHideHud ||
        _pointers.isNotEmpty ||
        _dragPosition != null) {
      return;
    }
    _hideTimer = Timer(const Duration(milliseconds: 3500), () {
      if (mounted) setState(() => _hudVisible = false);
    });
  }

  void _wake() {
    if (!_hudVisible) setState(() => _hudVisible = true);
    _armTimer();
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    super.dispose();
  }

  Future<void> _import() async {
    try {
      final path = widget.pickLyricFile != null
          ? await widget.pickLyricFile!()
          : (await openFile(
              acceptedTypeGroups: [
                const XTypeGroup(label: 'LRC 歌词', extensions: ['lrc']),
              ],
            ))?.path;
      if (path != null && mounted) {
        await ref.read(lyricProvider.notifier).importAndBindLyric(path);
      }
    } catch (error) {
      if (mounted) ref.read(lyricProvider.notifier).reportError(error);
    }
  }

  Widget _hud(String key, Widget child) => IgnorePointer(
    ignoring: !_hudVisible,
    child: AnimatedOpacity(
      key: ValueKey(key),
      opacity: _hudVisible ? 1 : 0,
      duration: const Duration(milliseconds: 280),
      child: child,
    ),
  );
  Map<ShortcutActivator, VoidCallback> _shortcuts(bool desktop) {
    final player = ref.read(playbackProvider.notifier);
    void act(VoidCallback action) {
      _wake();
      action();
    }

    return {
      const SingleActivator(LogicalKeyboardKey.escape): () =>
          Navigator.of(context).pop(),
      for (var i = 0; i < 3; i++)
        SingleActivator(
          [
            LogicalKeyboardKey.digit1,
            LogicalKeyboardKey.digit2,
            LogicalKeyboardKey.digit3,
          ][i],
        ): () => act(() {
          ref
              .read(pureStageProvider.notifier)
              .setStyle(PureStageStyle.values[i]);
        }),
      if (desktop) ...{
        const SingleActivator(LogicalKeyboardKey.space): () =>
            act(player.togglePlayPause),
        const SingleActivator(LogicalKeyboardKey.arrowLeft): () => act(() {
          player.seek(
            ref.read(playbackProvider).position - const Duration(seconds: 5),
          );
        }),
        const SingleActivator(LogicalKeyboardKey.arrowRight): () => act(() {
          player.seek(
            ref.read(playbackProvider).position + const Duration(seconds: 5),
          );
        }),
        const SingleActivator(
          LogicalKeyboardKey.arrowLeft,
          control: true,
        ): () =>
            act(player.previous),
        const SingleActivator(
          LogicalKeyboardKey.arrowRight,
          control: true,
        ): () =>
            act(player.next),
        const SingleActivator(LogicalKeyboardKey.arrowUp): () => act(() {
          player.setVolume(ref.read(playbackProvider).volume + 0.05);
        }),
        const SingleActivator(LogicalKeyboardKey.arrowDown): () => act(() {
          player.setVolume(ref.read(playbackProvider).volume - 0.05);
        }),
        const SingleActivator(LogicalKeyboardKey.keyM): () =>
            act(player.toggleMute),
        const SingleActivator(LogicalKeyboardKey.f11): () => act(() {
          ref.read(windowProvider.notifier).toggleFullScreen();
        }),
      },
    };
  }

  @override
  Widget build(BuildContext context) {
    final stage = ref.watch(pureStageProvider);
    final config = stage.config;
    ref.listen(
      pureStageProvider.select((s) => s.config.autoHideHud),
      (_, _) => _wake(),
    );
    final playback = ref.watch(playbackProvider);
    final lyrics = ref.watch(lyricProvider);
    final desktop = ref.watch(desktopWindowControllerProvider).isDesktop;
    final window = ref.watch(windowProvider);
    final player = ref.read(playbackProvider.notifier);
    final settings = ref.read(pureStageProvider.notifier);
    final doc = lyrics.document;
    final active =
        doc?.activeLineIndexAt(playback.position.inMilliseconds) ?? -1;
    if (_dragTrackId != playback.currentTrack?.id) _dragPosition = null;
    if (playback.isPlaying) {
      _vinylTurns = playback.position.inMilliseconds / 24000;
    }
    Widget lyricView() => SyncedLyricsView(
      document: doc,
      activeIndex: active,
      isLoading: lyrics.isLoading,
      onSeekLine: player.seek,
      onImportLyric: _import,
      onManageDirectories: () async {
        _hideTimer?.cancel();
        await Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => Scaffold(
              appBar: AppBar(title: const Text('歌词管理')),
              body: SafeArea(
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: LyricsPage(),
                ),
              ),
            ),
          ),
        );
        if (mounted) _wake();
      },
      pureStageStyle: true,
      transparentMode: true,
    );
    final line = active >= 0 ? doc!.lines[active] : null;
    return CallbackShortcuts(
      bindings: _shortcuts(desktop),
      child: Focus(
        autofocus: true,
        child: MouseRegion(
          onHover: (_) => _wake(),
          child: Listener(
            onPointerDown: (e) {
              _pointers.add(e.pointer);
              _wake();
            },
            onPointerUp: (e) {
              _pointers.remove(e.pointer);
              _wake();
            },
            onPointerCancel: (e) {
              _pointers.remove(e.pointer);
              setState(() => _dragPosition = null);
              _wake();
            },
            child: Scaffold(
              backgroundColor: Colors.transparent,
              body: WallpaperBackdrop(
                pureStageMode: true,
                crispWallpaper: config.crispWallpaper,
                child: SafeArea(
                  child: LayoutBuilder(
                    builder: (context, bounds) {
                      final wide = bounds.maxWidth >= 820;
                      return Stack(
                        children: [
                          Positioned.fill(
                            child: Padding(
                              padding: EdgeInsets.fromLTRB(
                                wide ? 48 : 16,
                                116,
                                wide ? 48 : 16,
                                152,
                              ),
                              child: switch (config.style) {
                                PureStageStyle.zen => const SizedBox.expand(),
                                PureStageStyle.stream => Column(
                                  children: [
                                    Expanded(child: lyricView()),
                                    Center(
                                      child: ConstrainedBox(
                                        constraints: const BoxConstraints(
                                          maxWidth: 420,
                                        ),
                                        child: _trackInfo(playback),
                                      ),
                                    ),
                                  ],
                                ),
                                PureStageStyle.vinylCard =>
                                  wide
                                      ? Row(
                                          children: [
                                            Expanded(
                                              child: _vinyl(playback, true),
                                            ),
                                            const SizedBox(width: 40),
                                            Expanded(child: lyricView()),
                                          ],
                                        )
                                      : Column(
                                          children: [
                                            _vinyl(playback, false),
                                            Expanded(child: lyricView()),
                                          ],
                                        ),
                              },
                            ),
                          ),
                          if (config.style == PureStageStyle.zen) ...[
                            Positioned(
                              left: 20,
                              bottom: 206,
                              width: math.min(340, bounds.maxWidth - 40),
                              child: GlassPanel(
                                blurSigma: 0,
                                tintOpacity: 0.08,
                                child: Padding(
                                  padding: const EdgeInsets.all(8),
                                  child: _trackInfo(playback),
                                ),
                              ),
                            ),
                            Positioned(
                              left: 24,
                              right: 24,
                              bottom: 146,
                              child: AnimatedSwitcher(
                                duration: const Duration(milliseconds: 280),
                                transitionBuilder: (child, animation) =>
                                    FadeTransition(
                                      opacity: animation,
                                      child: SlideTransition(
                                        position: Tween(
                                          begin: const Offset(0, 0.12),
                                          end: Offset.zero,
                                        ).animate(animation),
                                        child: child,
                                      ),
                                    ),
                                child: Column(
                                  key: ValueKey(line),
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      line?.text ??
                                          (lyrics.isLoading
                                              ? '正在读取歌词…'
                                              : '音乐与此刻'),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(
                                        fontSize: 22,
                                        shadows: _shadows,
                                      ),
                                    ),
                                    if (line?.translation != null)
                                      Text(
                                        line!.translation!,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        textAlign: TextAlign.center,
                                        style: const TextStyle(
                                          fontSize: 14,
                                          shadows: _shadows,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                          Positioned(
                            top: 8,
                            left: 12,
                            right: 12,
                            child: _hud(
                              'stage-top-hud',
                              Wrap(
                                alignment: WrapAlignment.spaceBetween,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                spacing: 8,
                                runSpacing: 4,
                                children: [
                                  TextButton.icon(
                                    style: TextButton.styleFrom(
                                      backgroundColor: Colors.black.withValues(
                                        alpha: 0.20,
                                      ),
                                      foregroundColor: Colors.white,
                                      shape: const StadiumBorder(),
                                    ),
                                    onPressed: () =>
                                        Navigator.of(context).pop(),
                                    icon: const Icon(Icons.arrow_back),
                                    label: const Text('返回 (Esc)'),
                                  ),
                                  Wrap(
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    spacing: 2,
                                    children: [
                                      for (final style in PureStageStyle.values)
                                        ChoiceChip(
                                          label: Text(style.displayName),
                                          selected: config.style == style,
                                          onSelected: (_) =>
                                              settings.setStyle(style),
                                        ),
                                      IconButton(
                                        tooltip: '清晰壁纸',
                                        isSelected: config.crispWallpaper,
                                        onPressed: () =>
                                            settings.setCrispWallpaper(
                                              !config.crispWallpaper,
                                            ),
                                        icon: const Icon(Icons.wallpaper),
                                      ),
                                      IconButton(
                                        tooltip: '导入 .lrc',
                                        onPressed: playback.currentTrack == null
                                            ? null
                                            : _import,
                                        icon: const Icon(
                                          Icons.file_open_outlined,
                                        ),
                                      ),
                                      IconButton(
                                        tooltip: '自动隐藏控件',
                                        isSelected: config.autoHideHud,
                                        onPressed: () =>
                                            settings.setAutoHideHud(
                                              !config.autoHideHud,
                                            ),
                                        icon: const Icon(
                                          Icons.visibility_outlined,
                                        ),
                                      ),
                                      if (desktop) ...[
                                        IconButton(
                                          tooltip: '全屏 (F11)',
                                          onPressed: ref
                                              .read(windowProvider.notifier)
                                              .toggleFullScreen,
                                          icon: const Icon(Icons.fullscreen),
                                        ),
                                        if (window.preferences.borderless ||
                                            window.preferences.fullScreen) ...[
                                          IconButton(
                                            tooltip: '最小化',
                                            onPressed: ref
                                                .read(windowProvider.notifier)
                                                .minimize,
                                            icon: const Icon(Icons.remove),
                                          ),
                                          IconButton(
                                            tooltip: '最大化 / 还原',
                                            onPressed: ref
                                                .read(windowProvider.notifier)
                                                .toggleMaximize,
                                            icon: const Icon(Icons.crop_square),
                                          ),
                                          IconButton(
                                            tooltip: '关闭',
                                            onPressed: ref
                                                .read(windowProvider.notifier)
                                                .close,
                                            icon: const Icon(Icons.close),
                                          ),
                                        ],
                                      ],
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ),
                          Positioned(
                            left: 16,
                            right: 16,
                            bottom: 16,
                            child: _hud(
                              'stage-bottom-hud',
                              Center(
                                child: ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    maxWidth: 680,
                                  ),
                                  child: _controls(playback),
                                ),
                              ),
                            ),
                          ),
                          if (stage.errorMessage != null ||
                              lyrics.errorMessage != null ||
                              playback.errorMessage != null)
                            Positioned(
                              left: 24,
                              right: 24,
                              bottom: 128,
                              child: Text(
                                stage.errorMessage ??
                                    lyrics.errorMessage ??
                                    playback.errorMessage!,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.orangeAccent,
                                  shadows: _shadows,
                                ),
                              ),
                            ),
                        ],
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  static const _shadows = [
    Shadow(color: Colors.black, blurRadius: 8),
    Shadow(color: Colors.black87, blurRadius: 22),
  ];
  Widget _cover(PlaybackState state, double size) {
    final path = state.currentTrack?.coverCachePath;
    final fallback = Icon(Icons.album_outlined, size: size * 0.6);
    return SizedBox(
      width: size,
      height: size,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: path == null
            ? fallback
            : Image.file(
                File(path),
                fit: BoxFit.cover,
                errorBuilder: (_, error, stack) => fallback,
              ),
      ),
    );
  }

  Widget _spectrum(PlaybackState s) => AudioSpectrumBars(
    isPlaying: s.isPlaying,
    positionMs: s.position.inMilliseconds,
    seedKey: s.currentTrack?.id ?? 'empty',
  );
  Widget _trackInfo(PlaybackState s) {
    final track = s.currentTrack;
    final dsp = ref.watch(audioEffectProvider).config.enabled;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _cover(s, 42),
        const SizedBox(width: 10),
        Flexible(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                track?.title ?? '暂无播放曲目',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(shadows: _shadows),
              ),
              Text(
                track?.artist ?? 'ACE MUSIC PLAYER',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 12, shadows: _shadows),
              ),
              Text(
                '${track?.format.toUpperCase() ?? 'LOCAL'} · ${track?.bitrate ?? 0} KBPS · ${dsp ? 'DSP' : 'BYPASS'}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 10,
                  fontFamily: 'monospace',
                  shadows: _shadows,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        _spectrum(s),
      ],
    );
  }

  Widget _vinyl(PlaybackState s, bool wide) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      if (wide)
        Flexible(
          child: AspectRatio(
            aspectRatio: 1,
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: AnimatedRotation(
                turns: _vinylTurns,
                duration: const Duration(milliseconds: 240),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: const RadialGradient(
                      colors: [
                        Color(0xFF292935),
                        Color(0xFF090A10),
                        Color(0xFF32343A),
                        Color(0xFF08090E),
                      ],
                      stops: [0, 0.55, 0.8, 1],
                    ),
                    border: Border.all(color: Colors.white24),
                    boxShadow: const [
                      BoxShadow(color: Colors.black38, blurRadius: 32),
                    ],
                  ),
                  child: Center(child: ClipOval(child: _cover(s, 130))),
                ),
              ),
            ),
          ),
        ),
      if (!wide) const SizedBox(height: 4),
      const Divider(height: 1, color: Colors.white24),
      const SizedBox(height: 12),
      _trackInfo(s),
      if (wide)
        Padding(
          padding: const EdgeInsets.all(12),
          child: Text(
            '${formatDuration(s.position.inMilliseconds)} / ${formatDuration(s.duration.inMilliseconds)}',
            style: const TextStyle(
              fontFamily: 'monospace',
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
        ),
    ],
  );
  Widget _controls(PlaybackState s) {
    final player = ref.read(playbackProvider.notifier);
    final max = s.duration.inMilliseconds.clamp(0, 1 << 53).toDouble();
    final value = (_dragPosition ?? s.position.inMilliseconds.toDouble()).clamp(
      0.0,
      max,
    );
    return GlassPanel(
      borderRadius: BorderRadius.circular(28),
      tintOpacity: 0.15,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Text(
                  formatDuration(value.toInt()),
                  style: const TextStyle(
                    fontSize: 11,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
                Expanded(
                  child: Slider(
                    key: const ValueKey('stage-progress'),
                    value: value,
                    max: max > 0 ? max : 1,
                    onChangeStart: s.currentTrack == null || max <= 0
                        ? null
                        : (v) {
                            _dragTrackId = s.currentTrack!.id;
                            _dragPosition = v;
                            _wake();
                          },
                    onChanged: s.currentTrack == null || max <= 0
                        ? null
                        : (v) => setState(() => _dragPosition = v),
                    onChangeEnd: (v) {
                      player.seek(Duration(milliseconds: v.round()));
                      setState(() => _dragPosition = null);
                      _wake();
                    },
                  ),
                ),
                Text(
                  formatDuration(max.toInt()),
                  style: const TextStyle(
                    fontSize: 11,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconButton(
                  tooltip: s.mode.displayName,
                  onPressed: player.cycleMode,
                  icon: Icon(switch (s.mode) {
                    PlaybackMode.sequence => Icons.trending_flat,
                    PlaybackMode.repeatAll => Icons.repeat,
                    PlaybackMode.repeatOne => Icons.repeat_one,
                    PlaybackMode.shuffle => Icons.shuffle,
                  }),
                ),
                IconButton(
                  tooltip: '上一首',
                  onPressed: s.currentTrack == null ? null : player.previous,
                  icon: const Icon(Icons.skip_previous),
                ),
                IconButton.filled(
                  tooltip: s.isPlaying ? '暂停' : '播放',
                  onPressed: player.togglePlayPause,
                  icon: Icon(s.isPlaying ? Icons.pause : Icons.play_arrow),
                ),
                IconButton(
                  tooltip: '下一首',
                  onPressed: s.currentTrack == null ? null : player.next,
                  icon: const Icon(Icons.skip_next),
                ),
                IconButton(
                  tooltip: s.isMuted ? '取消静音' : '静音',
                  onPressed: player.toggleMute,
                  icon: Icon(s.isMuted ? Icons.volume_off : Icons.volume_up),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
