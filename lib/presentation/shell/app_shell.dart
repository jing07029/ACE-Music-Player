import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/library_provider.dart';
import '../pages/library_page.dart';

import '../widgets/glass_panel.dart';

class AppShell extends ConsumerStatefulWidget {
  const AppShell({super.key});

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> {
  static const _labels = ['全部音乐', '文件夹', '歌词', '壁纸设置'];
  static const _icons = [
    Icons.library_music_outlined,
    Icons.folder_outlined,
    Icons.lyrics_outlined,
    Icons.wallpaper_outlined,
  ];
  int _selectedIndex = 0;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF202D49), Color(0xFF171E30), Color(0xFF251F35)],
        ),
      ),
      child: Scaffold(
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final wide = constraints.maxWidth >= 900;
              return Padding(
                padding: EdgeInsets.all(wide ? 24 : 12),
                child: Column(
                  children: [
                    Expanded(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (wide) ...[
                            SizedBox(width: 210, child: _sidebar()),
                            const SizedBox(width: 24),
                          ],
                          Expanded(child: _content()),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    const _PlaybackPlaceholder(),
                    if (!wide) ...[
                      const SizedBox(height: 8),
                      NavigationBar(
                        selectedIndex: _selectedIndex,
                        onDestinationSelected: _select,
                        backgroundColor: Colors.transparent,
                        destinations: [
                          for (var i = 0; i < _labels.length; i++)
                            NavigationDestination(
                              icon: Icon(_icons[i]),
                              label: _labels[i],
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }

  void _select(int index) => setState(() => _selectedIndex = index);

  Widget _sidebar() {
    return GlassPanel(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 24),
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
            const SizedBox(height: 36),
            for (var i = 0; i < _labels.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  leading: Icon(_icons[i]),
                  title: Text(_labels[i]),
                  selected: i == _selectedIndex,
                  selectedTileColor: Colors.white.withValues(alpha: 0.08),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  onTap: () => _select(i),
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
        else
          Expanded(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      _icons[_selectedIndex],
                      size: 64,
                      color: Colors.white54,
                    ),
                    const SizedBox(height: 24),
                    Text(
                      library
                          ? '让喜欢的音乐，在这里相遇'
                          : '${_labels[_selectedIndex]}，即将开启',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      library ? '添加本地音乐文件夹，开始你的聆听之旅' : '功能正在准备中',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.white60),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _PlaybackPlaceholder extends ConsumerWidget {
  const _PlaybackPlaceholder();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(libraryProvider);
    final selected = state.index.tracks
        .where((t) => t.id == state.selectedTrackId)
        .firstOrNull;
    return GlassPanel(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
        child: Row(
          children: [
            const Icon(Icons.album_outlined, size: 36, color: Colors.white38),
            const SizedBox(width: 16),
            Expanded(
              child: Text(
                selected == null
                    ? '暂无播放曲目'
                    : '${selected.title} · ${selected.artist}',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white60),
              ),
            ),
            const IconButton(
              onPressed: null,
              tooltip: '上一首',
              icon: Icon(Icons.skip_previous_rounded),
            ),
            const IconButton(
              onPressed: null,
              tooltip: '播放',
              icon: Icon(Icons.play_arrow_rounded),
            ),
            const IconButton(
              onPressed: null,
              tooltip: '下一首',
              icon: Icon(Icons.skip_next_rounded),
            ),
          ],
        ),
      ),
    );
  }
}
