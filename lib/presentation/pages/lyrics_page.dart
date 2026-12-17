import 'dart:io';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/platform/local_file_picker.dart';
import '../../domain/models/lyric_document.dart';
import '../../domain/models/track.dart';
import '../providers/library_provider.dart';
import '../providers/lyric_provider.dart';
import '../providers/playback_provider.dart';
import '../widgets/ace_icons.dart';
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
    final targetTrackId = ref.read(playbackProvider).currentTrack?.id;
    if (targetTrackId == null) return;
    try {
      final path = pickLyricFile != null
          ? await pickLyricFile!()
          : await ref.read(localFilePickerProvider).pickLyricFile();
      if (path != null && context.mounted) {
        await ref
            .read(lyricProvider.notifier)
            .importAndBindLyric(path, targetTrackId: targetTrackId);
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
            tintOpacity: 0.78,
            child: SizedBox(
              width: 520,
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'LYRIC DIRECTORIES',
                      style: TextStyle(
                        fontSize: 9.5,
                        fontFamily: 'monospace',
                        letterSpacing: 1.5,
                        color: Colors.white.withValues(alpha: 0.45),
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      '歌词文件夹',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Divider(
                      height: 1,
                      color: Colors.white.withValues(alpha: 0.10),
                    ),
                    Flexible(
                      child: SingleChildScrollView(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            for (final path in auto)
                              ListTile(
                                title: Text(
                                  path,
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    fontFamily: 'monospace',
                                  ),
                                ),
                                subtitle: const Text('自动识别'),
                              ),
                            for (final path in state.lyricDirectories)
                              ListTile(
                                title: Text(
                                  path,
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    fontFamily: 'monospace',
                                  ),
                                ),
                                subtitle: const Text('手动添加'),
                                trailing: AceIconButton(
                                  icon: AceIconType.close,
                                  tooltip: '移除歌词文件夹',
                                  size: 30,
                                  iconSize: 14,
                                  dangerHover: true,
                                  onPressed: () => ref
                                      .read(lyricProvider.notifier)
                                      .removeLyricDirectory(path),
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
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      children: [
                        OutlinedButton.icon(
                          onPressed: () async {
                            try {
                              final path = pickLyricDirectory != null
                                  ? await pickLyricDirectory!()
                                  : await ref
                                        .read(localFilePickerProvider)
                                        .pickDirectoryPath(forLyrics: true);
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
                          icon: const AceIcon(
                            AceIconType.addFolder,
                            size: 14,
                            color: Color(0xFFE8E6E1),
                          ),
                          label: const Text('添加文件夹'),
                        ),
                        FilledButton(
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
    final track = ref.watch(playbackProvider.select((s) => s.currentTrack));
    final isPlaying = ref.watch(playbackProvider.select((s) => s.isPlaying));
    final lyrics = ref.watch(lyricProvider);
    final accent = Theme.of(context).colorScheme.primary;

    if (track == null) {
      return Center(
        child: SingleChildScrollView(
          child: GlassPanel(
            tintOpacity: 0.48,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const AceIcon(
                    AceIconType.disc,
                    size: 46,
                    color: Colors.white38,
                    strokeWidth: 1.2,
                  ),
                  const SizedBox(height: 16),
                  const Text('前往「全部音乐」选择曲目播放', textAlign: TextAlign.center),
                  if (onGoToLibrary != null) ...[
                    const SizedBox(height: 14),
                    FilledButton(
                      onPressed: onGoToLibrary,
                      child: const Text('前往曲库'),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      );
    }

    final document = lyrics.document;
    final activeIndex = ref.watch(
      playbackProvider.select(
        (s) => document?.activeLineIndexAt(s.position.inMilliseconds) ?? -1,
      ),
    );
    final bound = ref.watch(
      libraryProvider.select((s) {
        final indexed = s.index.tracks
            .where((t) => t.id == track.id)
            .firstOrNull;
        return (indexed ?? track).customLyricPath;
      }),
    );
    final actions = [
      AceIconButton(
        icon: AceIconType.pureStage,
        tooltip: '纯净听歌',
        size: 34,
        iconSize: 15,
        active: onOpenPureStage != null,
        outlined: true,
        onPressed: onOpenPureStage,
      ),
      AceIconButton(
        icon: AceIconType.importFile,
        tooltip: '导入 .lrc',
        size: 34,
        iconSize: 15,
        outlined: true,
        onPressed: () => _import(context, ref),
      ),
      if (bound != null)
        AceIconButton(
          icon: AceIconType.unbind,
          tooltip: '解绑歌词',
          size: 34,
          iconSize: 15,
          outlined: true,
          onPressed: () => ref
              .read(lyricProvider.notifier)
              .clearCustomLyric(targetTrackId: track.id),
        ),
      AceIconButton(
        icon: AceIconType.folder,
        tooltip: '歌词文件夹',
        size: 34,
        iconSize: 15,
        outlined: true,
        onPressed: () => _directories(context),
      ),
    ];
    final view = SyncedLyricsView(
      document: document,
      activeIndex: activeIndex,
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

    Widget badge(String label, {bool highlighted = false}) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: highlighted
            ? accent.withValues(alpha: 0.14)
            : Colors.white.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(3),
        border: Border.all(
          color: highlighted
              ? accent.withValues(alpha: 0.45)
              : Colors.white.withValues(alpha: 0.16),
        ),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10.5,
          fontFamily: highlighted ? 'monospace' : null,
          color: highlighted ? accent : Colors.white70,
        ),
      ),
    );

    Widget details() => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          'TRACK RECORD',
          style: TextStyle(
            fontSize: 9.5,
            fontFamily: 'monospace',
            letterSpacing: 1.5,
            color: accent.withValues(alpha: 0.80),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          track.title,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w700,
            color: Color(0xFFF6F4EE),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          track.artist,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(color: Colors.white.withValues(alpha: 0.72)),
        ),
        Text(
          track.album,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 12.5,
            color: Colors.white.withValues(alpha: 0.48),
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            badge(track.format.toUpperCase(), highlighted: true),
            badge(source),
          ],
        ),
      ],
    );

    return Column(
      children: [
        if (lyrics.noticeMessage != null || lyrics.errorMessage != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              lyrics.errorMessage ?? lyrics.noticeMessage!,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12,
                color: lyrics.errorMessage != null
                    ? Colors.orangeAccent
                    : accent,
              ),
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
                      width: min(350, constraints.maxWidth * 0.36),
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(4, 16, 16, 16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _cover(
                              context,
                              track,
                              isPlaying,
                              min(260, constraints.maxHeight * 0.46),
                            ),
                            const SizedBox(height: 22),
                            details(),
                            const SizedBox(height: 16),
                            Divider(
                              height: 1,
                              color: Colors.white.withValues(alpha: 0.10),
                            ),
                            const SizedBox(height: 12),
                            Wrap(spacing: 6, runSpacing: 6, children: actions),
                          ],
                        ),
                      ),
                    ),
                    VerticalDivider(
                      width: 1,
                      color: Colors.white.withValues(alpha: 0.08),
                    ),
                    const SizedBox(width: 16),
                    Expanded(child: view),
                  ],
                );
              }
              return Column(
                children: [
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      _cover(context, track, isPlaying, 52),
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
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              track.artist,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                color: Colors.white.withValues(alpha: 0.65),
                              ),
                            ),
                            Text(
                              '${track.format.toUpperCase()} · $source',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 10.5,
                                fontFamily: 'monospace',
                                color: accent.withValues(alpha: 0.85),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Wrap(spacing: 8, runSpacing: 6, children: actions),
                  ),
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
        scale: playing ? 1 : 0.96,
        duration: const Duration(milliseconds: 500),
        curve: Curves.easeOutCubic,
        child: Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: Colors.white.withValues(alpha: 0.16)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.45),
                blurRadius: 24,
                offset: const Offset(0, 10),
              ),
              BoxShadow(
                color: Theme.of(context).colorScheme.primary
                    .withValues(alpha: playing ? 0.16 : 0.06),
                blurRadius: 30,
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(5),
            child: track.coverCachePath == null
                ? const ColoredBox(
                    color: Color(0xFF161C27),
                    child: Center(
                      child: AceIcon(
                        AceIconType.disc,
                        size: 42,
                        color: Colors.white30,
                      ),
                    ),
                  )
                : Image.file(
                    File(track.coverCachePath!),
                    cacheWidth: 480,
                    cacheHeight: 480,
                    fit: BoxFit.cover,
                    gaplessPlayback: true,
                    errorBuilder: (_, _, _) => const ColoredBox(
                      color: Color(0xFF161C27),
                      child: Center(
                        child: AceIcon(
                          AceIconType.disc,
                          size: 42,
                          color: Colors.white30,
                        ),
                      ),
                    ),
                  ),
          ),
        ),
      );
}
