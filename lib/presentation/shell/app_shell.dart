import '../pages/pure_listening_page.dart';

import 'package:flutter/services.dart';

import '../providers/audio_effect_provider.dart';
import '../providers/playback_provider.dart';
import '../providers/window_provider.dart';
import '../pages/settings_page.dart';
import '../widgets/desktop_title_bar.dart';
import '../pages/lyrics_page.dart';
import '../widgets/wallpaper_backdrop.dart';
import '../pages/wallpaper_studio_page.dart';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../widgets/playback_bar.dart';
import '../pages/library_page.dart';

import '../widgets/glass_panel.dart';

class AppShell extends ConsumerStatefulWidget {
  const AppShell({super.key});

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> {
  static const _labels = ['全部音乐', '文件夹', '歌词', '壁纸设置', '音效与设置'];
  static const _compactLabels = ['音乐', '文件夹', '歌词', '壁纸', '设置'];
  static const _icons = [
    Icons.library_music_outlined,
    Icons.folder_outlined,
    Icons.lyrics_outlined,
    Icons.wallpaper_outlined,
    Icons.tune,
  ];
  int _selectedIndex = 0;

  @override
  void initState() {
    super.initState();
    FocusManager.instance.addListener(_focusChanged);
  }

  void _focusChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    FocusManager.instance.removeListener(_focusChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(audioEffectProvider);
    ref.watch(windowProvider);
    final desktop = ref.watch(desktopWindowControllerProvider).isDesktop;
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
                    const DesktopTitleBar(),
                    Expanded(
                      child: LayoutBuilder(
                        builder: (context, constraints) {
                          final wide = constraints.maxWidth >= 900;
                          return Padding(
                            padding: EdgeInsets.all(wide ? 24 : 12),
                            child: Column(
                              children: [
                                Expanded(
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      if (wide) ...[
                                        SizedBox(width: 210, child: _sidebar()),
                                        const SizedBox(width: 24),
                                      ],
                                      Expanded(
                                        child: GlassPanel(
                                          blurSigma: 0,
                                          child: Padding(
                                            padding: const EdgeInsets.all(16),
                                            child: AnimatedSwitcher(
                                              duration: const Duration(
                                                milliseconds: 220,
                                              ),
                                              transitionBuilder:
                                                  (child, animation) =>
                                                      FadeTransition(
                                                        opacity: animation,
                                                        child: SlideTransition(
                                                          position: Tween(
                                                            begin: const Offset(
                                                              0,
                                                              0.015,
                                                            ),
                                                            end: Offset.zero,
                                                          ).animate(animation),
                                                          child: child,
                                                        ),
                                                      ),
                                              child: KeyedSubtree(
                                                key: ValueKey(_selectedIndex),
                                                child: _content(),
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 16),
                                PlaybackBar(
                                  onOpenLyrics: () => _select(2),
                                  onOpenPureStage: _openPureStage,
                                ),
                                if (!wide) ...[
                                  const SizedBox(height: 8),
                                  GlassPanel(
                                    child: NavigationBar(
                                      selectedIndex: _selectedIndex,
                                      onDestinationSelected: _select,
                                      backgroundColor: Colors.transparent,
                                      destinations: [
                                        for (var i = 0; i < _labels.length; i++)
                                          NavigationDestination(
                                            icon: Icon(_icons[i]),
                                            label: _compactLabels[i],
                                          ),
                                      ],
                                    ),
                                  ),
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
    final focused = FocusManager.instance.primaryFocus?.context;
    if (focused != null &&
        (focused.widget is EditableText ||
            focused.findAncestorWidgetOfExactType<EditableText>() != null)) {
      return {};
    }
    void guarded(VoidCallback action) => action();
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

  void _openPureStage() {
    Navigator.of(context).push(
      PageRouteBuilder<void>(
        transitionDuration: const Duration(milliseconds: 360),
        reverseTransitionDuration: const Duration(milliseconds: 360),
        pageBuilder: (_, animation, secondary) => const PureListeningPage(),
        transitionsBuilder: (_, animation, secondary, child) {
          final curved = CurvedAnimation(
            parent: animation,
            curve: Curves.easeOutCubic,
          );
          return FadeTransition(
            opacity: curved,
            child: ScaleTransition(
              scale: Tween<double>(begin: 0.985, end: 1).animate(curved),
              child: child,
            ),
          );
        },
      ),
    );
  }

  void _select(int index) => setState(() => _selectedIndex = index);

  Widget _sidebar() {
    return GlassPanel(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16),
              child: Text(
                'ACE',
                style: TextStyle(fontSize: 30, fontWeight: FontWeight.w700),
              ),
            ),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16),
              child: Text(
                'Music Player',
                style: TextStyle(color: Colors.white60),
              ),
            ),
            const SizedBox(height: 16),
            for (var i = 0; i < _labels.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    boxShadow: i == _selectedIndex
                        ? [
                            BoxShadow(
                              color: Theme.of(context).colorScheme.primary
                                  .withValues(alpha: 0.10),
                              blurRadius: 18,
                            ),
                          ]
                        : null,
                  ),
                  child: ListTile(
                    dense: true,
                    visualDensity: const VisualDensity(vertical: -2),
                    leading: Icon(_icons[i]),
                    title: Text(_labels[i]),
                    selected: i == _selectedIndex,
                    selectedTileColor: Theme.of(context).colorScheme.primary
                        .withValues(alpha: 0.18),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    onTap: () => _select(i),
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          _labels[_selectedIndex],
          style: Theme.of(context).textTheme.headlineMedium,
        ),
        const SizedBox(height: 8),
        const Text('ACE Music Player', style: TextStyle(color: Colors.white60)),
        if (library)
          Expanded(child: LibraryPage(folders: _selectedIndex == 1))
        else if (_selectedIndex == 4)
          const Expanded(child: SettingsPage())
        else if (_selectedIndex == 3)
          const Expanded(child: WallpaperStudioPage())
        else
          Expanded(
            child: LyricsPage(
              onGoToLibrary: () => _select(0),
              onOpenPureStage: _openPureStage,
            ),
          ),
      ],
    );
  }
}
