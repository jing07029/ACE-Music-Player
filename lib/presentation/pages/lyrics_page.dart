import 'dart:io';
import 'dart:math';

import 'package:file_selector/file_selector.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/models/lyric_document.dart';
import '../../domain/models/track.dart';
import '../providers/library_provider.dart';
import '../providers/lyric_provider.dart';
import '../providers/playback_provider.dart';
import '../widgets/glass_panel.dart';
import '../widgets/synced_lyrics_view.dart';

class LyricsPage extends ConsumerWidget {
  const LyricsPage({
    super.key,
    this.onGoToLibrary,
    this.onOpenPureStage,
    this.pickLyricFile,
    this.pickLyricDirectory,
  });
  final VoidCallback? onGoToLibrary, onOpenPureStage;
  final Future<String?> Function()? pickLyricFile, pickLyricDirectory;

  Future<void> _import(BuildContext context, WidgetRef ref) async {
    try {
      final path = pickLyricFile != null
          ? await pickLyricFile!()
          : (await openFile(
              acceptedTypeGroups: [
                const XTypeGroup(label: 'LRC 歌词', extensions: ['lrc']),
              ],
            ))?.path;
      if (path != null && context.mounted) {
        await ref.read(lyricProvider.notifier).importAndBindLyric(path);
      }
    } catch (error) {
      if (context.mounted) ref.read(lyricProvider.notifier).reportError(error);
    }
  }

  Future<void> _directories(BuildContext context) => showDialog<void>(
    context: context,
    builder: (context) => Consumer(
      builder: (context, ref, _) {
        final state = ref.watch(lyricProvider);
        final auto = ref.watch(
          libraryProvider.select((s) => s.index.autoDetectedLyricDirs),
        );
        return Dialog(
          backgroundColor: Colors.transparent,
          child: GlassPanel(
            child: SizedBox(
              width: 520,
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('歌词文件夹', style: TextStyle(fontSize: 22)),
                    Flexible(
                      child: SingleChildScrollView(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            for (final path in auto)
                              ListTile(
                                title: Text(path),
                                subtitle: const Text('自动识别'),
                              ),
                            for (final path in state.lyricDirectories)
                              ListTile(
                                title: Text(path),
                                subtitle: const Text('手动添加'),
                                trailing: IconButton(
                                  tooltip: '移除歌词文件夹',
                                  onPressed: () => ref
                                      .read(lyricProvider.notifier)
                                      .removeLyricDirectory(path),
                                  icon: const Icon(Icons.remove_circle_outline),
                                ),
                              ),
                            if (auto.isEmpty && state.lyricDirectories.isEmpty)
                              const Padding(
                                padding: EdgeInsets.all(16),
                                child: Text('尚未添加歌词文件夹'),
                              ),
                          ],
                        ),
                      ),
                    ),
                    if (state.errorMessage != null)
                      Text(
                        state.errorMessage!,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Colors.orangeAccent),
                      ),
                    Wrap(
                      spacing: 8,
                      children: [
                        TextButton.icon(
                          onPressed: () async {
                            try {
                              final path = pickLyricDirectory != null
                                  ? await pickLyricDirectory!()
                                  : await getDirectoryPath();
                              if (path != null && context.mounted) {
                                await ref
                                    .read(lyricProvider.notifier)
                                    .addLyricDirectory(path);
                              }
                            } catch (error) {
                              if (context.mounted) {
                                ref
                                    .read(lyricProvider.notifier)
                                    .reportError(error);
                              }
                            }
                          },
                          icon: const Icon(Icons.create_new_folder_outlined),
                          label: const Text('添加文件夹'),
                        ),
                        TextButton(
                          onPressed: () => Navigator.pop(context),
                          child: const Text('完成'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    ),
  );

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final playback = ref.watch(playbackProvider);
    final lyrics = ref.watch(lyricProvider);
    final track = playback.currentTrack;
    if (track == null) {
      return Center(
        child: SingleChildScrollView(
          child: GlassPanel(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.headphones, size: 48),
                  const SizedBox(height: 16),
                  const Text('前往「全部音乐」选择曲目播放', textAlign: TextAlign.center),
                  if (onGoToLibrary != null)
                    TextButton(
                      onPressed: onGoToLibrary,
                      child: const Text('前往曲库'),
                    ),
                ],
              ),
            ),
          ),
        ),
      );
    }
    final document = lyrics.document;
    final bound =
        ref
            .watch(libraryProvider)
            .index
            .tracks
            .where((t) => t.id == track.id)
            .firstOrNull
            ?.customLyricPath ??
        track.customLyricPath;
    final actions = [
      IconButton(
        tooltip: '纯净听歌',
        onPressed: onOpenPureStage,
        icon: const Icon(Icons.headphones_outlined),
      ),
      IconButton(
        tooltip: '导入 .lrc',
        onPressed: () => _import(context, ref),
        icon: const Icon(Icons.file_open_outlined),
      ),
      if (bound != null)
        IconButton(
          tooltip: '解绑歌词',
          onPressed: () => ref.read(lyricProvider.notifier).clearCustomLyric(),
          icon: const Icon(Icons.link_off),
        ),
      IconButton(
        tooltip: '歌词文件夹',
        onPressed: () => _directories(context),
        icon: const Icon(Icons.folder_outlined),
      ),
    ];
    final view = SyncedLyricsView(
      document: document,
      activeIndex:
          document?.activeLineIndexAt(playback.position.inMilliseconds) ?? -1,
      isLoading: lyrics.isLoading,
      onSeekLine: ref.read(playbackProvider.notifier).seek,
      onImportLyric: () => _import(context, ref),
      onManageDirectories: () => _directories(context),
    );
    final source = switch (document?.sourceType) {
      LyricSourceType.customBound => '手动绑定',
      LyricSourceType.embedded => '内嵌歌词',
      LyricSourceType.sameDirectory => '同目录匹配',
      LyricSourceType.lyricFolderExact => '精准匹配',
      LyricSourceType.lyricFolderFuzzy => '智能匹配',
      _ => '未匹配',
    };
    Widget details() => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          track.title,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
        ),
        Text(
          track.artist,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(color: Colors.white70),
        ),
        Text(
          track.album,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(color: Colors.white60),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            Chip(label: Text(track.format.toUpperCase())),
            Chip(label: Text(source)),
          ],
        ),
      ],
    );
    return Column(
      children: [
        if (lyrics.noticeMessage != null || lyrics.errorMessage != null)
          Text(
            lyrics.errorMessage ?? lyrics.noticeMessage!,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: lyrics.errorMessage != null
                  ? Colors.orangeAccent
                  : Colors.white70,
            ),
          ),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              if (constraints.maxWidth >= 860) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(
                      width: min(360, constraints.maxWidth * 0.37),
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          children: [
                            _cover(
                              context,
                              track,
                              playback.isPlaying,
                              min(280, constraints.maxHeight * 0.46),
                            ),
                            const SizedBox(height: 24),
                            details(),
                            Wrap(children: actions),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(child: view),
                  ],
                );
              }
              return Column(
                children: [
                  Row(
                    children: [
                      _cover(context, track, playback.isPlaying, 56),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              track.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            Text(
                              track.artist,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            Text(
                              '${track.format.toUpperCase()} · $source',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 11,
                                color: Colors.white70,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  Wrap(children: actions),
                  Expanded(child: view),
                ],
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _cover(BuildContext context, Track track, bool playing, double size) =>
      AnimatedScale(
        scale: playing ? 1 : 0.94,
        duration: const Duration(milliseconds: 700),
        curve: Curves.easeInOut,
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            boxShadow: [
              BoxShadow(
                color: Theme.of(context).colorScheme.primary
                    .withValues(alpha: 0.22),
                blurRadius: 28,
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: track.coverCachePath == null
                ? const ColoredBox(
                    color: Color(0xFF26334A),
                    child: Icon(Icons.album_outlined, size: 48),
                  )
                : Image.file(
                    File(track.coverCachePath!),
                    fit: BoxFit.cover,
                    errorBuilder: (_, _, _) =>
                        const Icon(Icons.album_outlined, size: 48),
                  ),
          ),
        ),
      );
}
