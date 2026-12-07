import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../pages/library_page.dart';
import '../pages/playlists_page.dart';
import '../pages/lyrics_page.dart';
import '../pages/pure_listening_page.dart';
import '../pages/settings_page.dart';
import '../pages/wallpaper_studio_page.dart';
import '../providers/audio_effect_provider.dart';
import '../providers/playback_provider.dart';
import '../providers/pure_stage_provider.dart';
import '../providers/window_provider.dart';
import '../widgets/ace_icons.dart';
import '../widgets/desktop_title_bar.dart';
import '../widgets/desktop_mini_widget.dart';
import '../widgets/glass_panel.dart';
import '../widgets/playback_bar.dart';
import '../widgets/wallpaper_backdrop.dart';

class AppShell extends ConsumerStatefulWidget {
  const AppShell({super.key});

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> {
  static const _labels = ['全部音乐', '文件夹', '歌单', '歌词', '壁纸设置', '音效与设置'];
  static const _compactLabels = ['音乐', '文件夹', '歌单', '歌词', '壁纸', '设置'];
  static const _subHeaders = [
    'LOCAL ARCHIVE / 本地无损曲库',
    'DIRECTORIES / 文件夹分类',
    'LOCAL PLAYLISTS / 本地歌单',
    'LYRICS WORKBENCH / 同步歌词',
    'WALLPAPER STUDIO / 背景与氛围',
    'AUDIO DSP & SYSTEM / 音效与窗口',
  ];
  static const _icons = [
    AceIconType.library,
    AceIconType.folder,
    AceIconType.playlist,
    AceIconType.lyrics,
    AceIconType.wallpaper,
    AceIconType.dsp,
  ];
  int _selectedIndex = 0;

  bool _isTextInputFocused() {
    final focused = FocusManager.instance.primaryFocus?.context;
    return focused != null &&
        (focused.widget is EditableText ||
            focused.findAncestorWidgetOfExactType<EditableText>() != null);
  }

  void _openPureStage() {
    Navigator.of(context).push(
      PageRouteBuilder<void>(
        transitionDuration: const Duration(milliseconds: 340),
        reverseTransitionDuration: const Duration(milliseconds: 280),
        pageBuilder: (_, _, _) => const PureListeningPage(),
        transitionsBuilder: (_, animation, _, child) {
          final curved = CurvedAnimation(
            parent: animation,
            curve: Curves.easeOutCubic,
          );
          return FadeTransition(
            opacity: curved,
            child: ScaleTransition(
              scale: Tween(begin: 0.97, end: 1.0).animate(curved),
              child: child,
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Keep startup preferences active without watching high-frequency streams.
    ref.watch(audioEffectProvider.select((s) => s.config.enabled));
    ref.watch(pureStageProvider.select((s) => s.config.style));
    final isFullScreen = ref.watch(
      windowProvider.select((s) => s.preferences.fullScreen),
    );
    final desktop = ref.watch(desktopWindowControllerProvider).isDesktop;
    ref.listen(windowProvider.select((s) => s.isDesktopMiniMode), (_, mini) {
      if (mini) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && ref.read(windowProvider).isDesktopMiniMode) {
            Navigator.of(context).popUntil((route) => route.isFirst);
          }
        });
      }
    });
    if (ref.watch(windowProvider.select((s) => s.isDesktopMiniMode))) {
      return const DesktopMiniWidget();
    }

    return CallbackShortcuts(
      bindings: desktop ? _shortcuts() : const {},
      child: FocusScope(
        child: Focus(
          autofocus: true,
          child: WallpaperBackdrop(
            child: Scaffold(
              body: SafeArea(
                child: Column(
                  children: [
                    // Hidden automatically in fullscreen (borderless && !fullScreen).
                    const DesktopTitleBar(),
                    Expanded(
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          final wide = constraints.maxWidth >= 900;
                          return Padding(
                            padding: EdgeInsets.all(wide ? 20 : 10),
                            child: Column(
                              children: [
                                Expanded(
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      if (wide) ...[
                                        SizedBox(
                                          width: 214,
                                          child: _sidebar(isFullScreen),
                                        ),
                                        const SizedBox(width: 20),
                                      ],
                                      Expanded(
                                        child: GlassPanel(
                                          blurSigma: 0,
                                          tintOpacity: 0.44,
                                          child: Padding(
                                            padding: const EdgeInsets.fromLTRB(
                                              22,
                                              18,
                                              22,
                                              12,
                                            ),
                                            child: _content(),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                // In fullscreen, hide the persistent bottom dock for
                                // a clean, distraction-free full-canvas experience.
                                if (!isFullScreen) ...[
                                  const SizedBox(height: 14),
                                  PlaybackBar(
                                    onOpenLyrics: () => _select(3),
                                    onOpenPureStage: _openPureStage,
                                  ),
                                ],
                                if (!wide) ...[
                                  const SizedBox(height: 8),
                                  _compactNavBar(),
                                ],
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Map<ShortcutActivator, VoidCallback> _shortcuts() {
    void guarded(VoidCallback action) {
      if (_isTextInputFocused()) return;
      action();
    }

    final playback = ref.read(playbackProvider.notifier);
    final windows = ref.read(windowProvider.notifier);
    return {
      const SingleActivator(LogicalKeyboardKey.space): () =>
          guarded(playback.togglePlayPause),
      const SingleActivator(LogicalKeyboardKey.arrowRight): () => guarded(
        () => playback.seek(
          ref.read(playbackProvider).position + const Duration(seconds: 5),
        ),
      ),
      const SingleActivator(LogicalKeyboardKey.arrowLeft): () => guarded(
        () => playback.seek(
          ref.read(playbackProvider).position - const Duration(seconds: 5),
        ),
      ),
      const SingleActivator(LogicalKeyboardKey.arrowRight, control: true): () =>
          guarded(playback.next),
      const SingleActivator(LogicalKeyboardKey.arrowLeft, control: true): () =>
          guarded(playback.previous),
      const SingleActivator(LogicalKeyboardKey.arrowUp): () => guarded(
        () => playback.setVolume(ref.read(playbackProvider).volume + 0.05),
      ),
      const SingleActivator(LogicalKeyboardKey.arrowDown): () => guarded(
        () => playback.setVolume(ref.read(playbackProvider).volume - 0.05),
      ),
      const SingleActivator(LogicalKeyboardKey.keyM): () =>
          guarded(playback.toggleMute),
      const SingleActivator(LogicalKeyboardKey.f11): () =>
          guarded(windows.toggleFullScreen),
      const SingleActivator(LogicalKeyboardKey.escape): () =>
          guarded(windows.exitFullScreen),
    };
  }

  void _select(int index) => setState(() => _selectedIndex = index);

  Widget _sidebar(bool isFullScreen) {
    final accent = Theme.of(context).colorScheme.primary;
    return GlassPanel(
      tintOpacity: 0.58,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 20, 12, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(width: 3, height: 22, color: accent),
                      const SizedBox(width: 10),
                      const Text(
                        'ACE',
                        style: TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 3.0,
                          color: Color(0xFFF6F4EE),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'LOCAL LOSSLESS',
                    style: TextStyle(
                      fontSize: 9.5,
                      fontFamily: 'monospace',
                      letterSpacing: 1.8,
                      color: Colors.white.withValues(alpha: 0.45),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            Divider(height: 1, color: Colors.white.withValues(alpha: 0.08)),
            const SizedBox(height: 14),
            for (var i = 0; i < _labels.length; i++)
              _SidebarNavItem(
                label: _labels[i],
                icon: _icons[i],
                selected: i == _selectedIndex,
                accent: accent,
                onTap: () => _select(i),
              ),
            const Spacer(),
            Divider(height: 1, color: Colors.white.withValues(alpha: 0.08)),
            const SizedBox(height: 10),
            InkWell(
              onTap: _openPureStage,
              borderRadius: BorderRadius.circular(5),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 9,
                ),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.09),
                  borderRadius: BorderRadius.circular(5),
                  border: Border.all(color: accent.withValues(alpha: 0.25)),
                ),
                child: Row(
                  children: [
                    AceIcon(AceIconType.pureStage, size: 15, color: accent),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        '纯净听歌舞台',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w500,
                          color: accent,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            if (isFullScreen) ...[
              const SizedBox(height: 8),
              InkWell(
                onTap: () => ref.read(windowProvider.notifier).exitFullScreen(),
                borderRadius: BorderRadius.circular(5),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 7,
                  ),
                  child: Row(
                    children: [
                      const AceIcon(
                        AceIconType.fullscreenExit,
                        size: 14,
                        color: Colors.white60,
                      ),
                      const SizedBox(width: 10),
                      Text(
                        '退出全屏 (Esc)',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: Colors.white.withValues(alpha: 0.60),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _compactNavBar() {
    final accent = Theme.of(context).colorScheme.primary;
    return GlassPanel(
      tintOpacity: 0.65,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            for (var i = 0; i < _labels.length; i++)
              Expanded(
                child: InkWell(
                  onTap: () => _select(i),
                  borderRadius: BorderRadius.circular(6),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        AceIcon(
                          _icons[i],
                          size: 17,
                          color: i == _selectedIndex ? accent : Colors.white60,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          _compactLabels[i],
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: i == _selectedIndex
                                ? FontWeight.w600
                                : FontWeight.w400,
                            color: i == _selectedIndex
                                ? accent
                                : Colors.white60,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _content() {
    final library = _selectedIndex < 2;
    final page = library
        ? LibraryPage(
            key: ValueKey('lib-$_selectedIndex'),
            folders: _selectedIndex == 1,
          )
        : _selectedIndex == 5
        ? const SettingsPage(key: ValueKey('settings'))
        : _selectedIndex == 4
        ? const WallpaperStudioPage(key: ValueKey('wallpaper'))
        : _selectedIndex == 2
        ? const PlaylistsPage(key: ValueKey('playlists'))
        : LyricsPage(
            key: const ValueKey('lyrics'),
            onGoToLibrary: () => _select(0),
            onOpenPureStage: _openPureStage,
          );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _subHeaders[_selectedIndex],
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 10,
                      fontFamily: 'monospace',
                      letterSpacing: 1.5,
                      color: Colors.white.withValues(alpha: 0.42),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _labels[_selectedIndex],
                    style: const TextStyle(
                      fontSize: 26,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.4,
                      color: Color(0xFFF6F4EE),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Divider(height: 1, color: Colors.white.withValues(alpha: 0.10)),
        Expanded(
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 220),
            transitionBuilder: (child, animation) => FadeTransition(
              opacity: animation,
              child: SlideTransition(
                position: Tween(
                  begin: const Offset(0, 0.015),
                  end: Offset.zero,
                ).animate(animation),
                child: child,
              ),
            ),
            child: page,
          ),
        ),
      ],
    );
  }
}

class _SidebarNavItem extends StatefulWidget {
  const _SidebarNavItem({
    required this.label,
    required this.icon,
    required this.selected,
    required this.accent,
    required this.onTap,
  });

  final String label;
  final AceIconType icon;
  final bool selected;
  final Color accent;
  final VoidCallback onTap;

  @override
  State<_SidebarNavItem> createState() => _SidebarNavItemState();
}

class _SidebarNavItemState extends State<_SidebarNavItem> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final activeColor = widget.selected
        ? widget.accent
        : (_hovered ? Colors.white : Colors.white.withValues(alpha: 0.70));
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        onEnter: (_) => setState(() => _hovered = true),
        onExit: (_) => setState(() => _hovered = false),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 140),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
            decoration: BoxDecoration(
              color: widget.selected
                  ? widget.accent.withValues(alpha: 0.12)
                  : (_hovered
                        ? Colors.white.withValues(alpha: 0.05)
                        : Colors.transparent),
              borderRadius: BorderRadius.circular(5),
              border: Border(
                left: BorderSide(
                  width: 2,
                  color: widget.selected ? widget.accent : Colors.transparent,
                ),
              ),
            ),
            child: Row(
              children: [
                AceIcon(widget.icon, size: 16, color: activeColor),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    widget.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: widget.selected
                          ? FontWeight.w600
                          : FontWeight.w400,
                      color: activeColor,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
