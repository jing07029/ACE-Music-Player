import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/utils/duration_formatter.dart';
import '../../domain/models/playback_mode.dart';
import '../../domain/models/pure_stage_config.dart';
import '../providers/audio_effect_provider.dart';
import '../providers/lyric_provider.dart';
import '../providers/playback_provider.dart';
import '../providers/pure_stage_provider.dart';
import '../providers/window_provider.dart';
import '../widgets/ace_icons.dart';
import '../widgets/audio_spectrum_bars.dart';
import '../widgets/glass_panel.dart';
import '../widgets/precision_bar.dart';
import '../widgets/rhine_disc_case.dart';
import '../widgets/synced_lyrics_view.dart';
import '../widgets/volume_control.dart';
import '../widgets/wallpaper_backdrop.dart';

class PureListeningPage extends ConsumerStatefulWidget {
  const PureListeningPage({super.key});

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

  Widget _hud(String key, Widget child) => IgnorePointer(
    ignoring: !_hudVisible,
    child: AnimatedOpacity(
      key: ValueKey(key),
      opacity: _hudVisible ? 1 : 0,
      duration: const Duration(milliseconds: 280),
      child: child,
    ),
  );

  AceIconType _modeIcon(PlaybackMode mode) => switch (mode) {
    PlaybackMode.sequence => AceIconType.modeSequence,
    PlaybackMode.repeatAll => AceIconType.modeRepeatAll,
    PlaybackMode.repeatOne => AceIconType.modeRepeatOne,
    PlaybackMode.shuffle => AceIconType.modeShuffle,
  };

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
          if (!ref.read(audioEffectProvider).isVolumeLocked) {
            player.adjustVolume(0.05);
          }
        }),
        const SingleActivator(LogicalKeyboardKey.arrowDown): () => act(() {
          if (!ref.read(audioEffectProvider).isVolumeLocked) {
            player.adjustVolume(-0.05);
          }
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
    final isFullScreen = window.preferences.fullScreen;
    final player = ref.read(playbackProvider.notifier);
    final settings = ref.read(pureStageProvider.notifier);
    final doc = lyrics.document;
    final active =
        doc?.activeLineIndexAt(playback.position.inMilliseconds) ?? -1;
    if (_dragTrackId != playback.currentTrack?.id) _dragPosition = null;
    if (playback.isPlaying) {
      _vinylTurns = playback.position.inMilliseconds / 24000;
    }

    Widget stageGestures(Widget child, {bool dismissible = false}) {
      if (desktop) return child;
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onHorizontalDragEnd: (details) {
          final velocity = details.primaryVelocity ?? 0;
          if (velocity < -260) player.next();
          if (velocity > 260) player.previous();
        },
        onVerticalDragEnd: dismissible
            ? (details) {
                if ((details.primaryVelocity ?? 0) > 260) {
                  Navigator.of(context).maybePop();
                }
              }
            : null,
        child: child,
      );
    }

    Widget lyricView() => SyncedLyricsView(
      document: doc,
      activeIndex: active,
      isLoading: lyrics.isLoading,
      onSeekLine: player.seek,
      pureStageStyle: true,
      transparentMode: true,
    );

    final line = active >= 0 ? doc!.lines[active] : null;
    const bottomReserve = 144.0;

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
                                wide ? 52 : 16,
                                isFullScreen ? 68 : 96,
                                wide ? 52 : 16,
                                bottomReserve,
                              ),
                              child: switch (config.style) {
                                PureStageStyle.zen => stageGestures(
                                  const SizedBox.expand(),
                                ),
                                PureStageStyle.stream => Column(
                                  children: [
                                    Expanded(child: lyricView()),
                                    const SizedBox(height: 8),
                                    Center(
                                      child: ConstrainedBox(
                                        constraints: const BoxConstraints(
                                          maxWidth: 440,
                                        ),
                                        child: stageGestures(
                                          _trackInfo(playback),
                                          dismissible: true,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                PureStageStyle.vinylCard =>
                                  wide
                                      ? Row(
                                          children: [
                                            Expanded(
                                              flex: 5,
                                              child: Center(
                                                child: stageGestures(
                                                  _discShowcase(playback, true),
                                                  dismissible: true,
                                                ),
                                              ),
                                            ),
                                            const SizedBox(width: 44),
                                            Expanded(
                                              flex: 6,
                                              child: lyricView(),
                                            ),
                                          ],
                                        )
                                      : Column(
                                          children: [
                                            stageGestures(
                                              _discShowcase(playback, false),
                                              dismissible: true,
                                            ),
                                            Expanded(child: lyricView()),
                                          ],
                                        ),
                              },
                            ),
                          ),
                          if (config.style == PureStageStyle.zen) ...[
                            Positioned(
                              left: 24,
                              bottom: 196,
                              width: math.min(350, bounds.maxWidth - 48),
                              child: GlassPanel(
                                blurSigma: 8,
                                tintOpacity: 0.24,
                                borderRadius: BorderRadius.circular(6),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 10,
                                  ),
                                  child: stageGestures(
                                    _trackInfo(playback),
                                    dismissible: true,
                                  ),
                                ),
                              ),
                            ),
                            Positioned(
                              left: 28,
                              right: 28,
                              bottom: 132,
                              child: AnimatedSwitcher(
                                duration: const Duration(milliseconds: 280),
                                transitionBuilder: (child, animation) =>
                                    FadeTransition(
                                      opacity: animation,
                                      child: SlideTransition(
                                        position: Tween(
                                          begin: const Offset(0, 0.14),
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
                                        fontSize: 24,
                                        fontWeight: FontWeight.w600,
                                        letterSpacing: 0.4,
                                        color: Color(0xFFFAF8F3),
                                        shadows: _shadows,
                                      ),
                                    ),
                                    if (line?.translation != null)
                                      Padding(
                                        padding: const EdgeInsets.only(top: 4),
                                        child: Text(
                                          line!.translation!,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          textAlign: TextAlign.center,
                                          style: TextStyle(
                                            fontSize: 14,
                                            color: Colors.white.withValues(
                                              alpha: 0.80,
                                            ),
                                            shadows: _shadows,
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                          // Top auto-hiding minimal HUD (ZERO min/max/close buttons in fullscreen!)
                          Positioned(
                            top: 12,
                            left: 16,
                            right: 16,
                            child: _hud(
                              'stage-top-hud',
                              stageGestures(
                                Wrap(
                                  alignment: WrapAlignment.spaceBetween,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  spacing: 8,
                                  runSpacing: 6,
                                  children: [
                                    InkWell(
                                      onTap: () => Navigator.of(context).pop(),
                                      borderRadius: BorderRadius.circular(5),
                                      hoverColor: Colors.white.withValues(
                                        alpha: 0.08,
                                      ),
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                          vertical: 7,
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            const AceIcon(
                                              AceIconType.back,
                                              size: 14,
                                              color: Colors.white,
                                            ),
                                            const SizedBox(width: 8),
                                            Text(
                                              desktop ? '返回 (Esc)' : '返回',
                                              style: const TextStyle(
                                                fontSize: 12,
                                                fontWeight: FontWeight.w500,
                                                color: Color(0xFFF6F4EE),
                                                shadows: _shadows,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                    Wrap(
                                      crossAxisAlignment:
                                          WrapCrossAlignment.center,
                                      spacing: 4,
                                      runSpacing: 4,
                                      children: [
                                        for (final style
                                            in PureStageStyle.values)
                                          TextButton(
                                            key: ValueKey(
                                              'stage-style-${style.name}',
                                            ),
                                            style: TextButton.styleFrom(
                                              foregroundColor:
                                                  config.style == style
                                                  ? Colors.white
                                                  : Colors.white70,
                                              backgroundColor:
                                                  Colors.transparent,
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 9,
                                                    vertical: 8,
                                                  ),
                                              shape:
                                                  const RoundedRectangleBorder(),
                                            ),
                                            onPressed: () =>
                                                settings.setStyle(style),
                                            child: Container(
                                              padding: const EdgeInsets.only(
                                                bottom: 5,
                                              ),
                                              decoration: BoxDecoration(
                                                border: Border(
                                                  bottom: BorderSide(
                                                    width: 1.5,
                                                    color: config.style == style
                                                        ? Theme.of(context)
                                                              .colorScheme
                                                              .primary
                                                        : Colors.transparent,
                                                  ),
                                                ),
                                              ),
                                              child: Text(
                                                style.displayName,
                                                style: TextStyle(
                                                  fontSize: 12,
                                                  fontWeight:
                                                      config.style == style
                                                      ? FontWeight.w600
                                                      : FontWeight.w400,
                                                  shadows: _shadows,
                                                ),
                                              ),
                                            ),
                                          ),
                                        const SizedBox(width: 4),
                                        AceIconButton(
                                          icon: AceIconType.crispWallpaper,
                                          tooltip: '清晰壁纸',
                                          active: config.crispWallpaper,
                                          size: 32,
                                          iconSize: 15,
                                          onPressed: () =>
                                              settings.setCrispWallpaper(
                                                !config.crispWallpaper,
                                              ),
                                        ),
                                        AceIconButton(
                                          icon: AceIconType.hudToggle,
                                          tooltip: '自动隐藏控件',
                                          active: config.autoHideHud,
                                          size: 32,
                                          iconSize: 15,
                                          onPressed: () =>
                                              settings.setAutoHideHud(
                                                !config.autoHideHud,
                                              ),
                                        ),
                                        if (desktop) ...[
                                          AceIconButton(
                                            icon: isFullScreen
                                                ? AceIconType.fullscreenExit
                                                : AceIconType.fullscreen,
                                            tooltip: isFullScreen
                                                ? '退出全屏 (F11)'
                                                : '全屏 (F11)',
                                            active: isFullScreen,
                                            size: 32,
                                            iconSize: 15,
                                            onPressed: ref
                                                .read(windowProvider.notifier)
                                                .toggleFullScreen,
                                          ),
                                          // Window chrome buttons ONLY in windowed borderless mode,
                                          // NEVER in fullscreen!
                                          if (window.preferences.borderless &&
                                              !isFullScreen) ...[
                                            AceIconButton(
                                              icon: AceIconType.minimize,
                                              tooltip: '最小化',
                                              size: 32,
                                              iconSize: 14,
                                              onPressed: ref
                                                  .read(windowProvider.notifier)
                                                  .minimize,
                                            ),
                                            AceIconButton(
                                              icon: window.isMaximized
                                                  ? AceIconType.restore
                                                  : AceIconType.maximize,
                                              tooltip: '最大化 / 还原',
                                              size: 32,
                                              iconSize: 13,
                                              onPressed: ref
                                                  .read(windowProvider.notifier)
                                                  .toggleMaximize,
                                            ),
                                            AceIconButton(
                                              icon: AceIconType.close,
                                              tooltip: '关闭',
                                              size: 32,
                                              iconSize: 14,
                                              dangerHover: true,
                                              onPressed: ref
                                                  .read(windowProvider.notifier)
                                                  .close,
                                            ),
                                          ],
                                        ],
                                      ],
                                    ),
                                  ],
                                ),
                                dismissible: true,
                              ),
                            ),
                          ),
                          // Transport controls remain available in fullscreen.
                          Positioned(
                            left: 16,
                            right: 16,
                            bottom: 16,
                            child: _hud(
                              'stage-bottom-hud',
                              Center(
                                child: ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    maxWidth: 660,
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
                              bottom: 120,
                              child: Text(
                                stage.errorMessage ??
                                    lyrics.errorMessage ??
                                    playback.errorMessage!,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.orangeAccent,
                                  fontSize: 12,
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
    final fallback = ColoredBox(
      color: const Color(0xFF161C27),
      child: Center(
        child: AceIcon(
          AceIconType.disc,
          size: size * 0.50,
          color: Colors.white38,
        ),
      ),
    );
    return SizedBox(
      width: size,
      height: size,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(4),
        child: path == null
            ? fallback
            : Image.file(
                File(path),
                fit: BoxFit.cover,
                gaplessPlayback: true,
                errorBuilder: (_, _, _) => fallback,
              ),
      ),
    );
  }

  Widget _spectrum(PlaybackState s) => AudioSpectrumBars(
    isPlaying: s.isPlaying,
    positionMs: s.position.inMilliseconds,
    seedKey: s.currentTrack?.id ?? 'empty',
    barCount: 12,
    height: 18,
  );

  Widget _trackInfo(PlaybackState s) {
    final track = s.currentTrack;
    final dsp = ref.watch(audioEffectProvider.select((e) => e.config.enabled));
    final accent = Theme.of(context).colorScheme.primary;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _cover(s, 44),
        const SizedBox(width: 12),
        Flexible(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                track?.title ?? '暂无播放曲目',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFFF6F4EE),
                  shadows: _shadows,
                ),
              ),
              Text(
                track?.artist ?? 'ACE MUSIC PLAYER',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  color: Colors.white.withValues(alpha: 0.72),
                  shadows: _shadows,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                '${track?.format.toUpperCase() ?? 'LOCAL'} · ${track?.bitrate ?? 0} KBPS · ${dsp ? 'DSP' : 'DIRECT'}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 9.5,
                  fontFamily: 'monospace',
                  letterSpacing: 1.0,
                  color: accent.withValues(alpha: 0.85),
                  shadows: _shadows,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 10),
        _spectrum(s),
      ],
    );
  }

  Widget _discShowcase(PlaybackState s, bool wide) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      if (wide)
        Flexible(
          child: Padding(
            padding: const EdgeInsets.only(bottom: 20),
            child: RhineDiscCase(
              track: s.currentTrack,
              turns: _vinylTurns,
              isPlaying: s.isPlaying,
              maxDimension: 270,
            ),
          ),
        ),
      if (!wide) const SizedBox(height: 4),
      Divider(height: 1, color: Colors.white.withValues(alpha: 0.16)),
      const SizedBox(height: 12),
      _trackInfo(s),
      if (wide)
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Text(
            '${formatDuration(s.position.inMilliseconds)}  /  ${formatDuration(s.duration.inMilliseconds)}',
            style: TextStyle(
              fontSize: 11,
              fontFamily: 'monospace',
              letterSpacing: 1.2,
              color: Colors.white.withValues(alpha: 0.65),
              fontFeatures: const [FontFeature.tabularFigures()],
              shadows: _shadows,
            ),
          ),
        ),
    ],
  );

  Widget _controls(PlaybackState s) {
    final player = ref.read(playbackProvider.notifier);
    final volumeLocked = ref.watch(
      audioEffectProvider.select((state) => state.isVolumeLocked),
    );
    final max = s.duration.inMilliseconds.clamp(0, 1 << 53).toDouble();
    final value = (_dragPosition ?? s.position.inMilliseconds.toDouble()).clamp(
      0.0,
      max,
    );
    return GlassPanel(
      borderRadius: BorderRadius.circular(8),
      blurSigma: 14,
      tintOpacity: 0.44,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Text(
                  formatDuration(value.toInt()),
                  style: TextStyle(
                    fontSize: 11,
                    fontFamily: 'monospace',
                    color: Colors.white.withValues(alpha: 0.72),
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: PrecisionBar(
                    key: const ValueKey('stage-progress'),
                    value: value,
                    max: max > 0 ? max : 1,
                    height: 18,
                    trackHeight: 2.0,
                    hoverTrackHeight: 4.5,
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
                const SizedBox(width: 12),
                Text(
                  formatDuration(max.toInt()),
                  style: TextStyle(
                    fontSize: 11,
                    fontFamily: 'monospace',
                    color: Colors.white.withValues(alpha: 0.50),
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Wrap(
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 10,
              children: [
                AceIconButton(
                  icon: _modeIcon(s.mode),
                  tooltip: s.mode.displayName,
                  size: 32,
                  iconSize: 15,
                  active:
                      s.mode == PlaybackMode.shuffle ||
                      s.mode == PlaybackMode.repeatOne,
                  onPressed: player.cycleMode,
                ),
                AceIconButton(
                  icon: AceIconType.prevTrack,
                  tooltip: '上一首',
                  size: 32,
                  iconSize: 16,
                  onPressed: s.currentTrack == null ? null : player.previous,
                ),
                AceIconButton(
                  icon: s.isPlaying ? AceIconType.pause : AceIconType.play,
                  tooltip: s.isPlaying ? '暂停' : '播放',
                  size: 36,
                  iconSize: 16,
                  primaryFilled: true,
                  onPressed: player.togglePlayPause,
                ),
                AceIconButton(
                  icon: AceIconType.nextTrack,
                  tooltip: '下一首',
                  size: 32,
                  iconSize: 16,
                  onPressed: s.currentTrack == null ? null : player.next,
                ),
                VolumeWheelRegion(
                  onStep: (delta) {
                    _wake();
                    if (!volumeLocked) player.adjustVolume(delta);
                  },
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AceIconButton(
                        icon: s.isMuted || s.volume == 0
                            ? AceIconType.volumeMuted
                            : AceIconType.volumeHigh,
                        tooltip: s.isMuted ? '取消静音' : '静音',
                        size: 32,
                        iconSize: 15,
                        onPressed: player.toggleMute,
                      ),
                      const SizedBox(width: 6),
                      SizedBox(
                        width: 92,
                        child: VolumeSlider(
                          sliderKey: const ValueKey('stage-volume'),
                          volume: s.volume,
                          muted: s.isMuted,
                          locked: volumeLocked,
                          onChanged: player.setVolume,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
