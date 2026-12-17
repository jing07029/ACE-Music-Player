import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/utils/duration_formatter.dart';
import '../../domain/models/playlist.dart';
import '../../domain/models/library_sort.dart';
import '../../domain/models/playback_mode.dart';
import '../providers/playlist_provider.dart';
import '../providers/library_provider.dart';
import '../providers/playback_provider.dart';
import '../widgets/ace_icons.dart';

Future<String?> _askName(BuildContext context, {String initial = ''}) =>
    showDialog<String>(
      context: context,
      builder: (_) => _NameDialog(initial: initial),
    );

class _NameDialog extends StatefulWidget {
  const _NameDialog({required this.initial});
  final String initial;
  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  late final controller = TextEditingController(text: widget.initial);
  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  void submit() {
    if (controller.text.trim().isNotEmpty) {
      Navigator.pop(context, controller.text.trim());
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.initial.isEmpty ? '新建歌单' : '重命名歌单'),
    content: TextField(
      key: const ValueKey('playlist-name-input'),
      controller: controller,
      autofocus: true,
      decoration: const InputDecoration(labelText: '歌单名称'),
      onSubmitted: (_) => submit(),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('取消'),
      ),
      TextButton(onPressed: submit, child: const Text('确定')),
    ],
  );
}

/// Shared by the single-track and batch library entry points.
Future<void> showAddToPlaylistDialog(
  BuildContext context,
  WidgetRef ref,
  Iterable<String> trackIds,
) async {
  final ids = trackIds.toList();
  await showDialog<void>(
    context: context,
    builder: (context) => Consumer(
      builder: (context, ref, _) {
        final state = ref.watch(playlistProvider);
        final notifier = ref.read(playlistProvider.notifier);
        return AlertDialog(
          title: const Text('加入歌单'),
          content: SizedBox(
            width: 360,
            child: state.isLoading
                ? const Text('正在加载歌单…')
                : SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (state.errorMessage != null)
                          Text(state.errorMessage!),
                        if (state.loadFailed)
                          TextButton(
                            onPressed: notifier.retryLoad,
                            child: const Text('重试加载'),
                          ),
                        for (final playlist in sortPlaylists(
                          state.playlists,
                          state.listSortField,
                          ascending: state.listSortAscending,
                        ))
                          ListTile(
                            title: Text(playlist.name),
                            onTap: () async {
                              try {
                                await notifier.addTracksToPlaylist(
                                  playlist.id,
                                  ids,
                                );
                                if (context.mounted) Navigator.pop(context);
                              } catch (_) {
                                /* Provider displays the failure. */
                              }
                            },
                          ),
                        TextButton(
                          key: const ValueKey('playlist-dialog-create'),
                          onPressed: state.loadFailed
                              ? null
                              : () async {
                                  final name = await _askName(context);
                                  if (name == null || !context.mounted) return;
                                  try {
                                    await notifier.createPlaylist(
                                      name,
                                      initialTrackIds: ids,
                                    );
                                    if (context.mounted) Navigator.pop(context);
                                  } catch (_) {
                                    /* Provider displays the failure. */
                                  }
                                },
                          child: const Text('新建歌单并加入'),
                        ),
                      ],
                    ),
                  ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('取消'),
            ),
          ],
        );
      },
    ),
  );
}

class PlaylistsPage extends ConsumerWidget {
  const PlaylistsPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(playlistProvider);
    final notifier = ref.read(playlistProvider.notifier);
    final tracksById = {
      for (final t in ref.watch(libraryProvider).index.tracks) t.id: t,
    };
    final playback = ref.read(playbackProvider.notifier);
    final currentTrackId = ref.watch(
      playbackProvider.select((s) => s.currentTrack?.id),
    );
    final selected = state.playlists
        .where((p) => p.id == state.selectedPlaylistId)
        .firstOrNull;
    final tracks = selected == null
        ? <Never>[]
        : resolvePlaylistTracks(selected, tracksById);
    Future<void> execute(Future<dynamic> action) async {
      try {
        await action;
      } catch (_) {
        /* Provider displays the failure. */
      }
    }

    Widget button(String text, VoidCallback? action, {String? key}) =>
        TextButton(
          key: key == null ? null : ValueKey(key),
          onPressed: action,
          child: Text(text),
        );
    final accent = Theme.of(context).colorScheme.primary;
    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 10,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    FilledButton.icon(
                      key: const ValueKey('playlist-create-button'),
                      onPressed: state.isLoading || state.loadFailed
                          ? null
                          : () async {
                              final name = await _askName(context);
                              if (name != null) {
                                await execute(notifier.createPlaylist(name));
                              }
                            },
                      icon: const AceIcon(
                        AceIconType.addFolder,
                        size: 14,
                        color: Color(0xFF0E1218),
                      ),
                      label: const Text('新建歌单'),
                    ),
                    Container(
                      height: 34,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.04),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.16),
                        ),
                      ),
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<PlaylistListSortField>(
                          value: state.listSortField,
                          isDense: true,
                          dropdownColor: const Color(0xFF141A24),
                          onChanged: (field) {
                            if (field != null) notifier.setListSort(field);
                          },
                          items: [
                            for (final field in PlaylistListSortField.values)
                              DropdownMenuItem(
                                value: field,
                                child: Text(
                                  field.displayName,
                                  style: const TextStyle(fontSize: 12.5),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                    OutlinedButton(
                      onPressed: () => notifier.setListSort(
                        state.listSortField,
                        ascending: !state.listSortAscending,
                      ),
                      child: Text(state.listSortAscending ? '升序 ↑' : '降序 ↓'),
                    ),
                  ],
                ),
                if (state.isLoading) const Text('正在加载歌单…'),
                if (state.errorMessage != null)
                  Text(
                    state.errorMessage!,
                    style: const TextStyle(color: Colors.orangeAccent),
                  ),
                if (state.loadFailed)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton(
                      onPressed: state.isLoading ? null : notifier.retryLoad,
                      child: const Text('重试加载'),
                    ),
                  ),
                if (!state.isLoading && state.playlists.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(12),
                    child: Text('创建你的第一个本地歌单'),
                  ),
                for (final playlist in sortPlaylists(
                  state.playlists,
                  state.listSortField,
                  ascending: state.listSortAscending,
                ))
                  Container(
                    margin: const EdgeInsets.only(top: 6),
                    decoration: BoxDecoration(
                      border: Border.all(
                        color: playlist.id == selected?.id
                            ? accent.withValues(alpha: 0.5)
                            : Colors.white12,
                      ),
                      borderRadius: BorderRadius.circular(5),
                    ),
                    child: ListTile(
                      key: ValueKey('playlist-${playlist.id}'),
                      selected: playlist.id == selected?.id,
                      title: Text(
                        playlist.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(
                        '${resolvePlaylistTracks(playlist, tracksById).length} 首有效曲目',
                      ),
                      onTap: () => notifier.selectPlaylist(playlist.id),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          AceIconButton(
                            icon: AceIconType.play,
                            tooltip: '播放',
                            onPressed: () => playback.playQueue(
                              resolvePlaylistTracks(playlist, tracksById),
                              mode: PlaybackMode.sequence,
                            ),
                          ),
                          PopupMenuButton<String>(
                            tooltip: '歌单操作',
                            onSelected: (action) async {
                              if (action == 'rename') {
                                final name = await _askName(
                                  context,
                                  initial: playlist.name,
                                );
                                if (name != null) {
                                  await execute(
                                    notifier.renamePlaylist(playlist.id, name),
                                  );
                                }
                              } else {
                                final confirmed = await showDialog<bool>(
                                  context: context,
                                  builder: (context) => AlertDialog(
                                    title: const Text('删除歌单？'),
                                    content: const Text('仅删除歌单，保留所有本地音频文件。'),
                                    actions: [
                                      TextButton(
                                        onPressed: () =>
                                            Navigator.pop(context, false),
                                        child: const Text('取消'),
                                      ),
                                      TextButton(
                                        onPressed: () =>
                                            Navigator.pop(context, true),
                                        child: const Text('删除'),
                                      ),
                                    ],
                                  ),
                                );
                                if (confirmed == true) {
                                  await execute(
                                    notifier.deletePlaylist(playlist.id),
                                  );
                                }
                              }
                            },
                            itemBuilder: (_) => const [
                              PopupMenuItem(
                                value: 'rename',
                                child: Text('重命名'),
                              ),
                              PopupMenuItem(value: 'delete', child: Text('删除')),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                if (selected != null) ...[
                  const SizedBox(height: 16),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: const Color(0xFF0E131D).withValues(alpha: 0.50),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.12),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'SELECTED PLAYLIST // 歌单队列',
                          style: TextStyle(
                            fontSize: 9.5,
                            fontFamily: 'monospace',
                            letterSpacing: 1.4,
                            color: accent.withValues(alpha: 0.80),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                selected.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFFF6F4EE),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              '${tracks.length} 首曲目',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontFamily: 'monospace',
                                color: Colors.white.withValues(alpha: 0.56),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            FilledButton.icon(
                              key: const ValueKey('playlist-play-all'),
                              onPressed: tracks.isEmpty
                                  ? null
                                  : () => playback.playQueue(
                                      tracks,
                                      mode: PlaybackMode.sequence,
                                    ),
                              icon: const AceIcon(
                                AceIconType.play,
                                size: 13,
                                color: Color(0xFF0E1218),
                              ),
                              label: const Text('播放歌单'),
                            ),
                            OutlinedButton.icon(
                              key: const ValueKey('playlist-play-shuffle'),
                              onPressed: tracks.isEmpty
                                  ? null
                                  : () => playback.playQueue(
                                      tracks,
                                      mode: PlaybackMode.shuffle,
                                    ),
                              icon: const AceIcon(
                                AceIconType.modeShuffle,
                                size: 14,
                                color: Color(0xFFE8E6E1),
                              ),
                              label: const Text('随机播放'),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Divider(
                          height: 1,
                          color: Colors.white.withValues(alpha: 0.08),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            ChoiceChip(
                              key: const ValueKey('playlist-order-custom'),
                              label: const Text('手动顺序'),
                              selected: selected.useCustomOrder,
                              onSelected: (_) => execute(
                                notifier.setPlaylistUseCustomOrder(
                                  selected.id,
                                  true,
                                ),
                              ),
                            ),
                            DropdownButton<LibrarySortField>(
                              key: const ValueKey('playlist-sort-field'),
                              value: selected.sortConfig.field,
                              underline: Container(
                                height: 1,
                                color: Colors.white.withValues(alpha: 0.16),
                              ),
                              onChanged: (field) {
                                if (field != null) {
                                  execute(
                                    notifier.setPlaylistSortField(
                                      selected.id,
                                      field,
                                    ),
                                  );
                                }
                              },
                              items: [
                                for (final field in LibrarySortField.values)
                                  DropdownMenuItem(
                                    value: field,
                                    child: Text(
                                      field.displayName,
                                      style: const TextStyle(fontSize: 13),
                                    ),
                                  ),
                              ],
                            ),
                            button(
                              selected.sortConfig.ascending ? '升序 ↑' : '降序 ↓',
                              () => execute(
                                notifier.togglePlaylistSortDirection(
                                  selected.id,
                                ),
                              ),
                              key: 'playlist-sort-direction',
                            ),
                            if (!selected.useCustomOrder)
                              OutlinedButton(
                                onPressed: () => execute(
                                  notifier.applyCurrentSortAsCustomOrder(
                                    selected.id,
                                    tracksById,
                                  ),
                                ),
                                child: const Text('固化为手动顺序'),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  if (tracks.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 28),
                      child: Center(
                        child: Text(
                          '从全部音乐中加入曲目，开始整理歌单',
                          style: TextStyle(
                            fontSize: 13,
                            color: Colors.white.withValues(alpha: 0.56),
                          ),
                        ),
                      ),
                    ),
                ],
              ],
            ),
          ),
        ),
        if (selected != null)
          SliverReorderableList(
            itemCount: tracks.length,
            onReorderItem: (oldIndex, newIndex) {
              if (selected.useCustomOrder) {
                execute(
                  notifier.reorderPlaylistTrack(
                    selected.id,
                    oldIndex,
                    newIndex > oldIndex ? newIndex + 1 : newIndex,
                  ),
                );
              }
            },
            itemBuilder: (context, index) {
              final track = tracks[index];
              final isCurrent = currentTrackId == track.id;
              return Container(
                key: ValueKey('playlist-track-${track.id}'),
                decoration: BoxDecoration(
                  border: Border(
                    left: BorderSide(
                      width: 2,
                      color: isCurrent ? accent : Colors.transparent,
                    ),
                    bottom: BorderSide(
                      color: Colors.white.withValues(alpha: 0.08),
                    ),
                  ),
                ),
                child: Material(
                  type: MaterialType.transparency,
                  child: ListTile(
                    tileColor: isCurrent
                        ? accent.withValues(alpha: 0.08)
                        : null,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 10),
                    leading: SizedBox(
                      width: 26,
                      child: Text(
                        '${index + 1}'.padLeft(2, '0'),
                        style: TextStyle(
                          fontSize: 11.5,
                          fontFamily: 'monospace',
                          color: isCurrent
                              ? accent
                              : Colors.white.withValues(alpha: 0.45),
                        ),
                      ),
                    ),
                    title: Text(
                      track.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: isCurrent
                            ? FontWeight.w600
                            : FontWeight.w400,
                        color: isCurrent ? accent : const Color(0xFFF0EEE8),
                      ),
                    ),
                    subtitle: Text(
                      '${track.artist} · ${formatDuration(track.durationMs)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: Colors.white.withValues(alpha: 0.50),
                      ),
                    ),
                    onTap: () => playback.playQueue(tracks, startIndex: index),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (selected.useCustomOrder) ...[
                          SizedBox(
                            width: 26,
                            child: ReorderableDragStartListener(
                              index: index,
                              child: const Tooltip(
                                message: '拖拽排序',
                                child: AceIcon(
                                  AceIconType.sort,
                                  size: 15,
                                  color: Colors.white54,
                                ),
                              ),
                            ),
                          ),
                          SizedBox(
                            width: 28,
                            child: IconButton(
                              padding: EdgeInsets.zero,
                              tooltip: '上移',
                              onPressed: index == 0
                                  ? null
                                  : () => execute(
                                      notifier.movePlaylistTrack(
                                        selected.id,
                                        track.id,
                                        -1,
                                      ),
                                    ),
                              icon: const Text(
                                '↑',
                                style: TextStyle(fontSize: 13),
                              ),
                            ),
                          ),
                          SizedBox(
                            width: 28,
                            child: IconButton(
                              padding: EdgeInsets.zero,
                              tooltip: '下移',
                              onPressed: index == tracks.length - 1
                                  ? null
                                  : () => execute(
                                      notifier.movePlaylistTrack(
                                        selected.id,
                                        track.id,
                                        1,
                                      ),
                                    ),
                              icon: const Text(
                                '↓',
                                style: TextStyle(fontSize: 13),
                              ),
                            ),
                          ),
                        ],
                        AceIconButton(
                          icon: AceIconType.close,
                          size: 28,
                          iconSize: 14,
                          tooltip: '移出歌单',
                          onPressed: () => execute(
                            notifier.removeTrackFromPlaylist(
                              selected.id,
                              track.id,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
      ],
    );
  }
}
