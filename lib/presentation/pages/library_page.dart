import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/utils/duration_formatter.dart';
import '../../domain/models/track.dart';
import '../providers/library_provider.dart';
import '../providers/playback_provider.dart';

class LibraryPage extends ConsumerWidget {
  const LibraryPage({super.key, required this.folders});
  final bool folders;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final playback = ref.watch(playbackProvider);
    final state = ref.watch(libraryProvider);
    final notifier = ref.read(libraryProvider.notifier);
    final busy = state.isLoading || state.isScanning;
    Future<void> pick() async {
      try {
        final path = await getDirectoryPath();
        if (path != null && context.mounted) await notifier.addDirectory(path);
      } catch (error) {
        if (context.mounted) notifier.reportError(error);
      }
    }

    final groups = <String, int>{};
    for (final track in state.index.tracks) {
      groups.update(track.folderName, (n) => n + 1, ifAbsent: () => 1);
    }
    final names = groups.keys.toList()..sort();
    final tracks = state.index.tracks
        .where(
          (t) =>
              !folders ||
              state.selectedFolder == null ||
              t.folderName == state.selectedFolder,
        )
        .toList();
    return CustomScrollView(
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.symmetric(vertical: 16),
          sliver: SliverList.list(
            children: [
              if (state.errorMessage != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text(
                    state.errorMessage!,
                    style: const TextStyle(color: Colors.orangeAccent),
                  ),
                ),
              if (busy) ...[
                const LinearProgressIndicator(),
                const SizedBox(height: 8),
                Text(
                  state.isLoading
                      ? '正在加载曲库'
                      : '正在扫描 ${state.scanProgress?.processedFiles ?? 0} / ${state.scanProgress?.totalFiles ?? 0}',
                ),
                if (state.scanProgress != null)
                  Text(
                    state.scanProgress!.currentFileName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                const SizedBox(height: 12),
              ],
              if (state.index.tracks.isEmpty) ...[
                const SizedBox(height: 32),
                const Icon(
                  Icons.library_music_outlined,
                  size: 64,
                  color: Colors.white54,
                ),
                const SizedBox(height: 24),
                Text(
                  '让喜欢的音乐，在这里相遇',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 12),
                const Text('添加本地音乐文件夹，开始你的聆听之旅', textAlign: TextAlign.center),
                const SizedBox(height: 24),
                Center(
                  child: FilledButton.icon(
                    onPressed: busy ? null : pick,
                    icon: const Icon(Icons.create_new_folder_outlined),
                    label: const Text('选择音乐文件夹'),
                  ),
                ),
              ] else
                Wrap(
                  spacing: 12,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text('共 ${state.index.tracks.length} 首曲目'),
                    FilledButton.icon(
                      onPressed: busy ? null : pick,
                      icon: const Icon(Icons.add),
                      label: const Text('添加文件夹'),
                    ),
                  ],
                ),
              if (state.index.rootDirectories.isNotEmpty) ...[
                const SizedBox(height: 12),
                Align(
                  alignment: Alignment.centerLeft,
                  child: OutlinedButton.icon(
                    onPressed: busy ? null : notifier.rescanAll,
                    icon: const Icon(Icons.refresh),
                    label: const Text('重新扫描'),
                  ),
                ),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final root in state.index.rootDirectories)
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 500),
                        child: InputChip(
                          label: Text(
                            root,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          onDeleted: busy
                              ? null
                              : () => notifier.removeDirectory(root),
                          deleteButtonTooltipMessage: '移除文件夹',
                        ),
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 16),
            ],
          ),
        ),
        if (folders && state.selectedFolder == null)
          SliverList.builder(
            itemCount: names.length,
            itemBuilder: (context, index) {
              final name = names[index];
              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: _GlassRow(
                  child: ListTile(
                    key: ValueKey('folder-$name'),
                    leading: const Icon(Icons.folder_outlined),
                    title: Text(name),
                    subtitle: Text('${groups[name]} 首曲目'),
                    onTap: () => notifier.selectFolder(name),
                  ),
                ),
              );
            },
          )
        else ...[
          if (folders)
            SliverToBoxAdapter(
              child: Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () => notifier.selectFolder(null),
                  icon: const Icon(Icons.arrow_back),
                  label: const Text('返回全部文件夹'),
                ),
              ),
            ),
          SliverList.builder(
            itemCount: tracks.length,
            itemBuilder: (context, index) {
              final track = tracks[index];
              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: _GlassRow(
                  child: ListTile(
                    key: ValueKey('track-${track.id}'),
                    selected:
                        playback.currentTrack?.id == track.id ||
                        state.selectedTrackId == track.id,
                    selectedTileColor: Theme.of(context).colorScheme.primary
                        .withValues(alpha: 0.18),
                    leading: playback.currentTrack?.id == track.id
                        ? Icon(
                            playback.isPlaying
                                ? Icons.volume_up
                                : Icons.pause_circle_outline,
                          )
                        : _Cover(track: track),
                    title: Text(
                      track.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(
                      '${track.artist} · ${track.album}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          track.format.toUpperCase(),
                          style: const TextStyle(fontSize: 11),
                        ),
                        Text(
                          formatDuration(track.durationMs),
                          style: const TextStyle(fontSize: 11),
                        ),
                      ],
                    ),
                    onTap: () {
                      notifier.selectTrack(track.id);
                      ref
                          .read(playbackProvider.notifier)
                          .playTrack(track, queue: tracks);
                    },
                  ),
                ),
              );
            },
          ),
        ],
      ],
    );
  }
}

class _Cover extends StatelessWidget {
  const _Cover({required this.track});
  final Track track;
  @override
  Widget build(BuildContext context) {
    const fallback = Icon(
      Icons.album_outlined,
      size: 40,
      color: Colors.white54,
    );
    return SizedBox(
      width: 40,
      height: 40,
      child: track.coverCachePath == null
          ? fallback
          : ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: Image.file(
                File(track.coverCachePath!),
                fit: BoxFit.cover,
                errorBuilder: (_, error, stack) => fallback,
              ),
            ),
    );
  }
}

class _GlassRow extends StatelessWidget {
  const _GlassRow({required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: const Color(0xFF101725).withValues(alpha: 0.65),
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
    ),
    child: Material(type: MaterialType.transparency, child: child),
  );
}
