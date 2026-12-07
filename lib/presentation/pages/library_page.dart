import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/utils/duration_formatter.dart';
import '../../domain/models/track.dart';
import '../providers/library_provider.dart';
import '../providers/playback_provider.dart';
import '../widgets/ace_icons.dart';

/// Rhine-inspired clean editorial track archive with hairline rows,
/// zero position-tick rebuilds (fine-grained `.select`), and lazy SliverList.
class LibraryPage extends ConsumerWidget {
  const LibraryPage({super.key, required this.folders});
  final bool folders;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Only subscribe to current track id & playing flag — NEVER rebuild
    // hundreds of tracks on every audio position tick!
    final currentTrackId = ref.watch(
      playbackProvider.select((s) => s.currentTrack?.id),
    );
    final isPlaying = ref.watch(playbackProvider.select((s) => s.isPlaying));
    final state = ref.watch(libraryProvider);
    final notifier = ref.read(libraryProvider.notifier);
    final busy = state.isLoading || state.isScanning;
    final accent = Theme.of(context).colorScheme.primary;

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
          padding: const EdgeInsets.symmetric(vertical: 14),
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
                const LinearProgressIndicator(minHeight: 2),
                const SizedBox(height: 8),
                Text(
                  state.isLoading
                      ? '正在加载曲库'
                      : '正在扫描 ${state.scanProgress?.processedFiles ?? 0} / ${state.scanProgress?.totalFiles ?? 0}',
                  style: const TextStyle(fontSize: 12.5),
                ),
                if (state.scanProgress != null)
                  Text(
                    state.scanProgress!.currentFileName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      fontFamily: 'monospace',
                      color: Colors.white.withValues(alpha: 0.55),
                    ),
                  ),
                const SizedBox(height: 12),
              ],
              if (state.index.tracks.isEmpty) ...[
                const SizedBox(height: 44),
                const Center(
                  child: AceIcon(
                    AceIconType.disc,
                    size: 54,
                    color: Colors.white38,
                    strokeWidth: 1.2,
                  ),
                ),
                const SizedBox(height: 20),
                Text(
                  '让喜欢的音乐，在这里相遇',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 8),
                Text(
                  '添加本地音乐文件夹，开始你的无损聆听之旅',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13,
                    color: Colors.white.withValues(alpha: 0.55),
                  ),
                ),
                const SizedBox(height: 24),
                Center(
                  child: FilledButton.icon(
                    onPressed: busy ? null : pick,
                    icon: const AceIcon(
                      AceIconType.addFolder,
                      size: 15,
                      color: Color(0xFF0E1218),
                    ),
                    label: const Text('选择音乐文件夹'),
                  ),
                ),
              ] else
                Wrap(
                  spacing: 12,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      '共 ${state.index.tracks.length} 首曲目',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: Colors.white.withValues(alpha: 0.68),
                      ),
                    ),
                    FilledButton.icon(
                      onPressed: busy ? null : pick,
                      icon: const AceIcon(
                        AceIconType.addFolder,
                        size: 14,
                        color: Color(0xFF0E1218),
                      ),
                      label: const Text('添加文件夹'),
                    ),
                    if (state.index.rootDirectories.isNotEmpty)
                      OutlinedButton.icon(
                        onPressed: busy ? null : notifier.rescanAll,
                        icon: const AceIcon(
                          AceIconType.rescan,
                          size: 14,
                          color: Color(0xFFE8E6E1),
                        ),
                        label: const Text('重新扫描'),
                      ),
                  ],
                ),
              if (state.index.rootDirectories.isNotEmpty) ...[
                if (state.index.tracks.isEmpty) ...[
                  const SizedBox(height: 12),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: OutlinedButton.icon(
                      onPressed: busy ? null : notifier.rescanAll,
                      icon: const AceIcon(
                        AceIconType.rescan,
                        size: 14,
                        color: Color(0xFFE8E6E1),
                      ),
                      label: const Text('重新扫描'),
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    for (final root in state.index.rootDirectories)
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 500),
                        child: InputChip(
                          label: Text(
                            root,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontFamily: 'monospace',
                            ),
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
              const SizedBox(height: 10),
            ],
          ),
        ),
        if (folders && state.selectedFolder == null)
          SliverList.builder(
            itemCount: names.length,
            itemBuilder: (context, index) {
              final name = names[index];
              return _HairlineRow(
                child: ListTile(
                  key: ValueKey('folder-$name'),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 4,
                  ),
                  leading: const AceIcon(
                    AceIconType.folder,
                    size: 18,
                    color: Colors.white70,
                  ),
                  title: Text(
                    name,
                    style: const TextStyle(fontWeight: FontWeight.w500),
                  ),
                  subtitle: Text(
                    '${groups[name]} 首曲目',
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.white.withValues(alpha: 0.50),
                    ),
                  ),
                  onTap: () => notifier.selectFolder(name),
                ),
              );
            },
          )
        else ...[
          if (folders)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: () => notifier.selectFolder(null),
                    icon: const AceIcon(
                      AceIconType.back,
                      size: 14,
                      color: Color(0xFFE8E6E1),
                    ),
                    label: const Text('返回全部文件夹'),
                  ),
                ),
              ),
            ),
          SliverList.builder(
            itemCount: tracks.length,
            itemBuilder: (context, index) {
              final track = tracks[index];
              final isCurrent = currentTrackId == track.id;
              final isSelected = isCurrent || state.selectedTrackId == track.id;
              return _HairlineRow(
                active: isCurrent,
                accent: accent,
                child: ListTile(
                  key: ValueKey('track-${track.id}'),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 2,
                  ),
                  selected: isSelected,
                  selectedTileColor: accent.withValues(alpha: 0.10),
                  leading: isCurrent
                      ? Container(
                          width: 40,
                          height: 40,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: accent.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(4),
                            border: Border.all(
                              color: accent.withValues(alpha: 0.40),
                            ),
                          ),
                          child: AceIcon(
                            isPlaying ? AceIconType.play : AceIconType.pause,
                            size: 15,
                            color: accent,
                          ),
                        )
                      : _Cover(track: track),
                  title: Text(
                    track.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: isCurrent ? FontWeight.w600 : FontWeight.w400,
                      color: isCurrent ? accent : const Color(0xFFF0EEE8),
                    ),
                  ),
                  subtitle: Text(
                    '${track.artist} · ${track.album}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      color: Colors.white.withValues(alpha: 0.50),
                    ),
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          border: Border.all(
                            color: (isCurrent ? accent : Colors.white)
                                .withValues(alpha: isCurrent ? 0.50 : 0.16),
                          ),
                          borderRadius: BorderRadius.circular(2),
                        ),
                        child: Text(
                          track.format.toUpperCase(),
                          style: TextStyle(
                            fontSize: 9.5,
                            fontFamily: 'monospace',
                            color: isCurrent
                                ? accent
                                : Colors.white.withValues(alpha: 0.65),
                          ),
                        ),
                      ),
                      const SizedBox(width: 14),
                      SizedBox(
                        width: 46,
                        child: Text(
                          formatDuration(track.durationMs),
                          textAlign: TextAlign.right,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontFamily: 'monospace',
                            color: Colors.white.withValues(alpha: 0.52),
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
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
    const fallback = ColoredBox(
      color: Color(0xFF161C27),
      child: Center(
        child: AceIcon(AceIconType.disc, size: 18, color: Colors.white38),
      ),
    );
    return Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: Colors.white.withValues(alpha: 0.10)),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(3),
        child: track.coverCachePath == null
            ? fallback
            : Image.file(
                File(track.coverCachePath!),
                fit: BoxFit.cover,
                gaplessPlayback: true,
                errorBuilder: (_, _, _) => fallback,
              ),
      ),
    );
  }
}

class _HairlineRow extends StatelessWidget {
  const _HairlineRow({required this.child, this.active = false, this.accent});

  final Widget child;
  final bool active;
  final Color? accent;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      border: Border(
        left: BorderSide(
          width: 2,
          color: active ? (accent ?? Colors.white) : Colors.transparent,
        ),
        bottom: BorderSide(color: Colors.white.withValues(alpha: 0.07)),
      ),
    ),
    child: Material(type: MaterialType.transparency, child: child),
  );
}
