import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/platform/local_file_picker.dart';
import '../../core/utils/duration_formatter.dart';
import '../../core/utils/library_query.dart';
import '../../domain/models/library_sort.dart';
import '../../domain/models/track.dart';
import '../providers/library_provider.dart';
import '../providers/playback_provider.dart';
import '../widgets/ace_icons.dart';
import 'playlists_page.dart';

/// Rhine-inspired clean editorial track archive with hairline rows,
/// zero position-tick rebuilds (fine-grained `.select`), and lazy SliverList.
class LibraryPage extends ConsumerStatefulWidget {
  const LibraryPage({super.key, required this.folders});
  final bool folders;

  @override
  ConsumerState<LibraryPage> createState() => _LibraryPageState();
}

class _LibraryPageState extends ConsumerState<LibraryPage> {
  int _clearSearchRevision = 0;
  bool _mobileManageExpanded = false;

  void _clearSearch() {
    setState(() => _clearSearchRevision++);
    ref.read(libraryProvider.notifier).setSearchQuery('');
  }

  @override
  Widget build(BuildContext context) {
    final folders = widget.folders;
    // Only subscribe to current track id & playing flag — NEVER rebuild
    // hundreds of tracks on every audio position tick!
    final currentTrackId = ref.watch(
      playbackProvider.select((s) => s.currentTrack?.id),
    );
    final isPlaying = ref.watch(playbackProvider.select((s) => s.isPlaying));
    final state = ref.watch(libraryProvider);
    final notifier = ref.read(libraryProvider.notifier);
    final busy = state.isLoading || state.isScanning;
    final writesBlocked = busy || state.loadFailed;
    final accent = Theme.of(context).colorScheme.primary;
    final compact = MediaQuery.sizeOf(context).width < 600;
    final compactWithTracks = compact && state.index.tracks.isNotEmpty;

    final picker = ref.watch(localFilePickerProvider);
    final permissions = picker.isAndroid
        ? ref.watch(androidStoragePermissionsProvider).value
        : null;

    Future<AndroidStoragePermissionStatus> requestAudio() async {
      final result = await picker.requestAudioPermissions();
      if (context.mounted) ref.invalidate(androidStoragePermissionsProvider);
      return result;
    }

    Future<void> authorize() async {
      try {
        await requestAudio();
      } catch (error) {
        if (context.mounted) notifier.reportError(error);
      }
    }

    Future<void> quickScan() async {
      try {
        final status = permissions ?? await picker.checkStoragePermissions();
        if (!context.mounted) return;
        final granted =
            status.canReadAudio || (await requestAudio()).canReadAudio;
        if (!granted || !context.mounted) return;
        final directories = await picker.detectCommonMusicDirectories();
        if (!context.mounted) return;
        if (directories.isEmpty) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('未找到可读取的常用目录，请手动选择音乐文件夹。')),
          );
          return;
        }
        await notifier.addDirectories(directories);
      } catch (error) {
        if (context.mounted) notifier.reportError(error);
      }
    }

    Future<void> pick() async {
      try {
        final path = await picker.pickDirectoryPath();
        if (!context.mounted) return;
        if (picker.isAndroid) ref.invalidate(androidStoragePermissionsProvider);
        if (path != null) await notifier.addDirectory(path);
      } catch (error) {
        if (context.mounted) notifier.reportError(error);
      }
    }

    final groups = <String, int>{};
    for (final track in state.index.tracks) {
      groups.update(track.folderName, (n) => n + 1, ifAbsent: () => 1);
    }
    final names = groups.keys.toList()..sort();
    final query = state.searchQuery;
    final searching = query.trim().isNotEmpty;
    final folder = folders ? state.selectedFolder : null;
    final tracks = filterAndSortTracks(
      state.index.tracks,
      query: query,
      folderName: folder,
      sort: state.sortConfig,
    );
    Future<void> deleteSelected() async {
      final count = state.selectedTrackIds.length;
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('删除本地文件？'),
          content: Text('将永久删除 $count 个本地文件，此操作无法撤销。'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('取消'),
            ),
            TextButton(
              key: const ValueKey('library-confirm-delete'),
              onPressed: () => Navigator.pop(context, true),
              child: const Text('永久删除'),
            ),
          ],
        ),
      );
      if (confirmed == true && context.mounted) {
        await notifier.removeSelectedTracks(deleteFiles: true);
      }
    }

    Widget buildDirectoryChips() => Wrap(
      spacing: 8,
      runSpacing: 6,
      children: [
        for (final root in state.index.rootDirectories)
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 500),
            child: InputChip(
              visualDensity: compact ? VisualDensity.compact : null,
              label: Text(
                root,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 11.5, fontFamily: 'monospace'),
              ),
              onDeleted: writesBlocked
                  ? null
                  : () => notifier.removeDirectory(root),
              deleteButtonTooltipMessage: '移除文件夹',
            ),
          ),
      ],
    );

    Widget buildSortMenu({required bool dense}) =>
        PopupMenuButton<LibrarySortField>(
          tooltip: '排序方式',
          onSelected: notifier.setSortField,
          itemBuilder: (_) => [
            for (final field in LibrarySortField.values)
              PopupMenuItem(value: field, child: Text(field.displayName)),
          ],
          child: Container(
            height: dense ? 30 : 34,
            padding: EdgeInsets.symmetric(horizontal: dense ? 8 : 11),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.04),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const AceIcon(
                  AceIconType.sort,
                  size: 12.5,
                  color: Colors.white70,
                ),
                SizedBox(width: dense ? 5 : 7),
                Text(
                  state.sortConfig.field.displayName,
                  style: TextStyle(
                    fontSize: dense ? 12 : 12.5,
                    color: const Color(0xFFE8E6E1),
                  ),
                ),
              ],
            ),
          ),
        );

    return CustomScrollView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      slivers: [
        SliverPadding(
          padding: compactWithTracks
              ? const EdgeInsets.fromLTRB(0, 8, 0, 4)
              : const EdgeInsets.symmetric(vertical: 14),
          sliver: SliverList.list(
            children: [
              if (state.errorMessage != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Text(
                    state.errorMessage!,
                    style: const TextStyle(color: Colors.orangeAccent),
                  ),
                ),
              if (state.loadFailed)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    onPressed: state.isLoading ? null : notifier.retryLoad,
                    child: const Text('重试加载'),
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
                const SizedBox(height: 10),
              ],
              if (picker.isAndroid &&
                  (!compactWithTracks || permissions?.canReadAudio == false))
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (permissions?.canReadAudio == false) ...[
                        const Text('读取本机音乐需要存储权限'),
                        TextButton(
                          onPressed: busy ? null : authorize,
                          child: const Text('授权读取音乐'),
                        ),
                      ],
                      if (!compactWithTracks)
                        OutlinedButton(
                          onPressed: writesBlocked ? null : quickScan,
                          child: const Text('快速扫描本机音乐目录'),
                        ),
                    ],
                  ),
                ),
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
                    onPressed: writesBlocked ? null : pick,
                    icon: const AceIcon(
                      AceIconType.addFolder,
                      size: 15,
                      color: Color(0xFF0E1218),
                    ),
                    label: const Text('选择音乐文件夹'),
                  ),
                ),
              ] else if (compactWithTracks) ...[
                _LibrarySearch(
                  query: query,
                  compact: true,
                  onChanged: notifier.setSearchQuery,
                  clearRevision: _clearSearchRevision,
                  onClear: _clearSearch,
                ),
                if (searching)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      '找到 ${tracks.length} / ${folder == null ? state.index.tracks.length : groups[folder] ?? 0} 首',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 5,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(right: 2),
                      child: Text(
                        '共 ${state.index.tracks.length} 首曲目',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: Colors.white.withValues(alpha: 0.62),
                        ),
                      ),
                    ),
                    buildSortMenu(dense: true),
                    Tooltip(
                      message: state.sortConfig.ascending ? '升序' : '降序',
                      child: _CompactActionPill(
                        key: const ValueKey('library-sort-direction'),
                        label: state.sortConfig.ascending ? '↑' : '↓',
                        onTap: notifier.toggleSortDirection,
                      ),
                    ),
                    _CompactActionPill(
                      key: const ValueKey('library-batch-toggle'),
                      label: state.selectionMode ? '退出' : '批量',
                      active: state.selectionMode,
                      accent: accent,
                      onTap: busy
                          ? null
                          : () => notifier.toggleSelectionMode(),
                    ),
                    _CompactActionPill(
                      key: const ValueKey('library-mobile-manage-toggle'),
                      icon: AceIconType.folder,
                      label: state.index.rootDirectories.isEmpty
                          ? '目录'
                          : '目录(${state.index.rootDirectories.length})',
                      active: _mobileManageExpanded,
                      accent: accent,
                      onTap: () => setState(
                        () => _mobileManageExpanded = !_mobileManageExpanded,
                      ),
                    ),
                  ],
                ),
                AnimatedSize(
                  duration: const Duration(milliseconds: 200),
                  alignment: Alignment.topCenter,
                  child: _mobileManageExpanded
                      ? Container(
                          key: const ValueKey('library-mobile-manage-drawer'),
                          margin: const EdgeInsets.only(top: 8),
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.04),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.12),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Wrap(
                                spacing: 8,
                                runSpacing: 6,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  FilledButton.icon(
                                    onPressed: writesBlocked ? null : pick,
                                    icon: const AceIcon(
                                      AceIconType.addFolder,
                                      size: 13.5,
                                      color: Color(0xFF0E1218),
                                    ),
                                    label: const Text('添加文件夹'),
                                  ),
                                  if (state.index.rootDirectories.isNotEmpty)
                                    OutlinedButton.icon(
                                      onPressed: writesBlocked
                                          ? null
                                          : notifier.rescanAll,
                                      icon: const AceIcon(
                                        AceIconType.rescan,
                                        size: 13.5,
                                        color: Color(0xFFE8E6E1),
                                      ),
                                      label: const Text('重新扫描'),
                                    ),
                                  if (picker.isAndroid)
                                    OutlinedButton(
                                      onPressed: writesBlocked
                                          ? null
                                          : quickScan,
                                      child: const Text('快速扫描本机音乐目录'),
                                    ),
                                ],
                              ),
                              if (state.index.rootDirectories.isNotEmpty) ...[
                                const SizedBox(height: 8),
                                buildDirectoryChips(),
                              ],
                            ],
                          ),
                        )
                      : const SizedBox.shrink(),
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
                      onPressed: writesBlocked ? null : pick,
                      icon: const AceIcon(
                        AceIconType.addFolder,
                        size: 14,
                        color: Color(0xFF0E1218),
                      ),
                      label: const Text('添加文件夹'),
                    ),
                    if (state.index.rootDirectories.isNotEmpty)
                      OutlinedButton.icon(
                        onPressed: writesBlocked ? null : notifier.rescanAll,
                        icon: const AceIcon(
                          AceIconType.rescan,
                          size: 14,
                          color: Color(0xFFE8E6E1),
                        ),
                        label: const Text('重新扫描'),
                      ),
                  ],
                ),
              if (state.index.tracks.isNotEmpty) ...[
                if (!compactWithTracks) ...[
                  const SizedBox(height: 12),
                  _LibrarySearch(
                    query: query,
                    compact: false,
                    onChanged: notifier.setSearchQuery,
                    clearRevision: _clearSearchRevision,
                    onClear: _clearSearch,
                  ),
                  if (searching)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(
                        '找到 ${tracks.length} / ${folder == null ? state.index.tracks.length : groups[folder] ?? 0} 首',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      buildSortMenu(dense: false),
                      TextButton(
                        key: const ValueKey('library-sort-direction'),
                        onPressed: notifier.toggleSortDirection,
                        child: Text(state.sortConfig.ascending ? '升序 ↑' : '降序 ↓'),
                      ),
                      OutlinedButton(
                        key: const ValueKey('library-batch-toggle'),
                        onPressed: busy
                            ? null
                            : () => notifier.toggleSelectionMode(),
                        child: Text(state.selectionMode ? '退出批量管理' : '批量管理'),
                      ),
                    ],
                  ),
                ],
                AnimatedSize(
                  duration: const Duration(milliseconds: 200),
                  alignment: Alignment.topCenter,
                  child: state.selectionMode
                      ? Container(
                          margin: const EdgeInsets.only(top: 10),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: accent.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(5),
                            border: Border.all(
                              color: accent.withValues(alpha: 0.28),
                            ),
                          ),
                          child: Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                '已选 ${state.selectedTrackIds.length} 首',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  color: accent,
                                ),
                              ),
                              TextButton(
                                onPressed: busy
                                    ? null
                                    : () => notifier.selectAllTracks(
                                        tracks.map((t) => t.id),
                                      ),
                                child: const Text('全选'),
                              ),
                              TextButton(
                                onPressed: busy
                                    ? null
                                    : notifier.clearSelection,
                                child: const Text('取消全选'),
                              ),
                              TextButton(
                                key: const ValueKey('library-add-to-playlist'),
                                onPressed:
                                    busy || state.selectedTrackIds.isEmpty
                                    ? null
                                    : () => showAddToPlaylistDialog(
                                        context,
                                        ref,
                                        state.index.tracks
                                            .where(
                                              (t) => state.selectedTrackIds
                                                  .contains(t.id),
                                            )
                                            .map((t) => t.id),
                                      ),
                                child: const Text('加入歌单'),
                              ),
                              TextButton(
                                onPressed:
                                    writesBlocked ||
                                        state.selectedTrackIds.isEmpty
                                    ? null
                                    : () => notifier.removeSelectedTracks(),
                                child: const Text('从曲库移除'),
                              ),
                              TextButton(
                                style: TextButton.styleFrom(
                                  foregroundColor: const Color(0xFFFF7A7A),
                                ),
                                onPressed:
                                    writesBlocked ||
                                        state.selectedTrackIds.isEmpty
                                    ? null
                                    : deleteSelected,
                                child: const Text('删除本地文件'),
                              ),
                              TextButton(
                                onPressed: busy
                                    ? null
                                    : () => notifier.toggleSelectionMode(false),
                                child: const Text('完成'),
                              ),
                            ],
                          ),
                        )
                      : const SizedBox.shrink(),
                ),
              ],
              if (!compactWithTracks &&
                  state.index.rootDirectories.isNotEmpty) ...[
                if (state.index.tracks.isEmpty) ...[
                  const SizedBox(height: 12),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: OutlinedButton.icon(
                      onPressed: writesBlocked ? null : notifier.rescanAll,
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
                buildDirectoryChips(),
              ],
              SizedBox(height: compactWithTracks ? 4 : 10),
            ],
          ),
        ),
        if (folders && folder == null && !searching)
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
          if (folder != null)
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
          if (state.index.tracks.isNotEmpty && tracks.isEmpty)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 42),
                child: Column(
                  children: [
                    const AceIcon(
                      AceIconType.search,
                      size: 28,
                      color: Colors.white30,
                    ),
                    const SizedBox(height: 10),
                    Text(
                      '未找到匹配的本地曲目',
                      style: TextStyle(
                        fontSize: 13.5,
                        color: Colors.white.withValues(alpha: 0.56),
                      ),
                    ),
                    if (searching)
                      TextButton(
                        onPressed: _clearSearch,
                        child: const Text('清除搜索'),
                      ),
                  ],
                ),
              ),
            )
          else
            SliverList.builder(
              itemCount: tracks.length,
              itemBuilder: (context, index) {
                final track = tracks[index];
                final isCurrent = currentTrackId == track.id;
                final isSelected =
                    isCurrent || state.selectedTrackId == track.id;
                return _HairlineRow(
                  active: isCurrent,
                  accent: accent,
                  child: ListTile(
                    key: ValueKey('track-${track.id}'),
                    dense: compact,
                    visualDensity: compact
                        ? const VisualDensity(vertical: -1)
                        : null,
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: compact ? 4 : 12,
                      vertical: compact ? 0 : 2,
                    ),
                    selected: state.selectionMode
                        ? state.selectedTrackIds.contains(track.id)
                        : isSelected,
                    selectedTileColor: accent.withValues(alpha: 0.10),
                    leading: state.selectionMode
                        ? Checkbox(
                            value: state.selectedTrackIds.contains(track.id),
                            onChanged: busy
                                ? null
                                : (_) =>
                                      notifier.toggleTrackSelection(track.id),
                          )
                        : isCurrent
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
                    title: _trackLabel(
                      track.title,
                      query: query,
                      accent: accent,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: isCurrent
                            ? FontWeight.w600
                            : FontWeight.w400,
                        color: isCurrent ? accent : const Color(0xFFF0EEE8),
                      ),
                    ),
                    subtitle: _trackLabel(
                      track.artist,
                      suffix: ' · ${track.album}',
                      query: query,
                      accent: accent,
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.white.withValues(alpha: 0.50),
                      ),
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (!state.selectionMode)
                          AceIconButton(
                            icon: AceIconType.addToPlaylist,
                            tooltip: '加入歌单',
                            size: compact ? 30 : 34,
                            iconSize: compact ? 15 : 17,
                            onPressed: busy
                                ? null
                                : () => showAddToPlaylistDialog(context, ref, [
                                    track.id,
                                  ]),
                          ),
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
                        SizedBox(width: compact ? 8 : 14),
                        SizedBox(
                          width: compact ? 38 : 46,
                          child: Text(
                            formatDuration(track.durationMs),
                            textAlign: TextAlign.right,
                            style: TextStyle(
                              fontSize: 11.5,
                              fontFamily: 'monospace',
                              color: Colors.white.withValues(alpha: 0.52),
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                    onTap: busy
                        ? null
                        : () {
                            if (state.selectionMode) {
                              notifier.toggleTrackSelection(track.id);
                              return;
                            }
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

Widget _trackLabel(
  String text, {
  String suffix = '',
  required String query,
  required Color accent,
  required TextStyle style,
}) {
  final ranges = query.trim().isEmpty
      ? const <({int start, int end})>[]
      : findSearchHighlightRanges(text, query);
  if (ranges.isEmpty) {
    return Text(
      '$text$suffix',
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: style,
    );
  }
  var offset = 0;
  final spans = <TextSpan>[];
  for (final range in ranges) {
    if (offset < range.start) {
      spans.add(TextSpan(text: text.substring(offset, range.start)));
    }
    spans.add(
      TextSpan(
        text: text.substring(range.start, range.end),
        style: TextStyle(color: accent, fontWeight: FontWeight.w600),
      ),
    );
    offset = range.end;
  }
  spans.add(TextSpan(text: '${text.substring(offset)}$suffix'));
  return Text.rich(
    TextSpan(children: spans),
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
    style: style,
  );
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
                cacheWidth: 96,
                cacheHeight: 96,
                filterQuality: FilterQuality.medium,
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

class _CompactActionPill extends StatelessWidget {
  const _CompactActionPill({
    super.key,
    required this.label,
    required this.onTap,
    this.icon,
    this.active = false,
    this.accent,
  });

  final String label;
  final VoidCallback? onTap;
  final AceIconType? icon;
  final bool active;
  final Color? accent;

  @override
  Widget build(BuildContext context) {
    final tint = active ? (accent ?? Theme.of(context).colorScheme.primary) : null;
    return Material(
      color: active
          ? tint!.withValues(alpha: 0.14)
          : Colors.white.withValues(alpha: 0.04),
      borderRadius: BorderRadius.circular(6),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(6),
        child: Container(
          height: 30,
          padding: const EdgeInsets.symmetric(horizontal: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(6),
            border: Border.all(
              color: active
                  ? tint!.withValues(alpha: 0.45)
                  : Colors.white.withValues(alpha: 0.16),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                AceIcon(
                  icon!,
                  size: 12,
                  color: active ? tint : Colors.white70,
                ),
                const SizedBox(width: 4),
              ],
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: active ? FontWeight.w600 : FontWeight.w400,
                  color: onTap == null
                      ? Colors.white38
                      : (active ? tint : const Color(0xFFE8E6E1)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LibrarySearch extends StatefulWidget {
  const _LibrarySearch({
    required this.query,
    required this.compact,
    required this.onChanged,
    required this.clearRevision,
    required this.onClear,
  });
  final String query;
  final bool compact;
  final ValueChanged<String> onChanged;
  final int clearRevision;
  final VoidCallback onClear;
  @override
  State<_LibrarySearch> createState() => _LibrarySearchState();
}

class _LibrarySearchState extends State<_LibrarySearch> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.query,
  );
  @override
  void didUpdateWidget(covariant _LibrarySearch oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.clearRevision != widget.clearRevision) {
      _controller.value = TextEditingValue.empty;
    } else if (!_controller.value.isComposingRangeValid &&
        _controller.text != widget.query) {
      _controller.value = TextEditingValue(
        text: widget.query,
        selection: TextSelection.collapsed(offset: widget.query.length),
      );
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    return TextField(
      key: const ValueKey('library-search-input'),
      controller: _controller,
      textInputAction: TextInputAction.search,
      onChanged: widget.onChanged,
      style: const TextStyle(fontSize: 13, color: Color(0xFFF0EEE8)),
      decoration: InputDecoration(
        hintText: widget.compact
            ? '搜索歌名 / 歌手 / 拼音首字母'
            : '搜索歌名 / 歌手 / 专辑 / 拼音首字母（支持空格分词）',
        hintStyle: TextStyle(
          fontSize: 12.5,
          color: Colors.white.withValues(alpha: 0.40),
        ),
        isDense: true,
        filled: true,
        fillColor: const Color(0xFF0E131C).withValues(alpha: 0.55),
        contentPadding: EdgeInsets.symmetric(
          horizontal: 12,
          vertical: widget.compact ? 8 : 10,
        ),
        prefixIcon: const Padding(
          padding: EdgeInsets.only(left: 12, right: 8),
          child: AceIcon(AceIconType.search, size: 15, color: Colors.white54),
        ),
        prefixIconConstraints: const BoxConstraints(
          minWidth: 34,
          minHeight: 34,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(5),
          borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.13)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(5),
          borderSide: BorderSide(color: accent.withValues(alpha: 0.72)),
        ),
        suffixIcon: widget.query.isEmpty
            ? null
            : IconButton(
                tooltip: '清除搜索',
                icon: const AceIcon(AceIconType.close, size: 14),
                onPressed: widget.onClear,
              ),
      ),
    );
  }
}
