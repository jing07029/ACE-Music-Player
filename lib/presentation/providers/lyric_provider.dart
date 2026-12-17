import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../../core/platform/local_file_picker.dart';
import '../../data/lyrics/lyric_repository_impl.dart';
import '../../domain/models/lyric_document.dart';
import '../../domain/models/track.dart';
import '../../domain/repositories/lyric_repository.dart';
import 'library_provider.dart';
import 'playback_provider.dart';

final lyricRepositoryProvider = Provider<LyricRepository>(
  (ref) => LyricRepositoryImpl(
    settingsRepository: ref.watch(settingsRepositoryProvider),
    safStorage: ref.watch(androidSafStorageProvider),
  ),
);
final lyricProvider = NotifierProvider<LyricNotifier, LyricState>(
  LyricNotifier.new,
);

class LyricState {
  LyricState({
    this.trackId,
    this.document,
    List<String> lyricDirectories = const [],
    this.isLoading = false,
    this.noticeMessage,
    this.errorMessage,
  }) : lyricDirectories = List.unmodifiable(lyricDirectories);
  final String? trackId;
  final LyricDocument? document;
  final List<String> lyricDirectories;
  final bool isLoading;
  final String? noticeMessage, errorMessage;
}

class LyricNotifier extends Notifier<LyricState> {
  int _revision = 0;
  Future<void> _mutations = Future.value();
  LyricRepository get _repository => ref.read(lyricRepositoryProvider);

  @override
  LyricState build() {
    ref.listen(playbackProvider.select((s) => s.currentTrack), (
      previous,
      next,
    ) {
      if (next?.id == state.trackId &&
          next?.customLyricPath != null &&
          state.document?.sourceType == LyricSourceType.customBound &&
          state.document?.sourcePath == next?.customLyricPath) {
        return;
      }
      if (previous?.id != next?.id ||
          previous?.customLyricPath != next?.customLyricPath) {
        unawaited(reloadCurrent());
      }
    });
    ref.listen(
      libraryProvider.select((s) => s.index.autoDetectedLyricDirs),
      (_, _) => unawaited(reloadCurrent()),
    );
    unawaited(
      Future.microtask(() async {
        try {
          final directories = await _repository.loadLyricDirectories();
          if (!ref.mounted) return;
          _set(directories: directories);
          await reloadCurrent();
        } catch (error) {
          if (ref.mounted) reportError(error);
        }
      }),
    );
    return LyricState();
  }

  void _set({
    String? trackId,
    LyricDocument? document,
    bool isLoading = false,
    List<String>? directories,
    String? notice,
    String? error,
  }) {
    state = LyricState(
      trackId: trackId ?? state.trackId,
      document: document,
      lyricDirectories: directories ?? state.lyricDirectories,
      isLoading: isLoading,
      noticeMessage: notice,
      errorMessage: error,
    );
  }

  Track? get _track {
    final current = ref.read(playbackProvider).currentTrack;
    if (current == null) return null;
    return ref
            .read(libraryProvider)
            .index
            .tracks
            .where((t) => t.id == current.id)
            .firstOrNull ??
        current;
  }

  Future<void> reloadCurrent() async {
    final revision = ++_revision;
    final track = _track;
    state = LyricState(
      trackId: track?.id,
      isLoading: track != null,
      lyricDirectories: state.lyricDirectories,
    );
    if (track == null) return;
    try {
      final document = await _repository.resolveForTrack(
        track,
        additionalSearchDirectories: ref
            .read(libraryProvider)
            .index
            .autoDetectedLyricDirs,
      );
      if (ref.mounted && revision == _revision) _set(document: document);
    } catch (error) {
      if (ref.mounted && revision == _revision) {
        _set(error: '歌词加载失败，请检查文件或文件夹：$error');
      }
    }
  }

  Future<void> _serialize(Future<void> Function() action) {
    _mutations = _mutations.then((_) async {
      if (!ref.mounted) return;
      try {
        await action();
      } catch (error) {
        if (ref.mounted) reportError(error);
      }
    });
    return _mutations;
  }

  void _checkTarget(String targetId) {
    if (ref.read(playbackProvider).currentTrack?.id != targetId &&
        !ref
            .read(libraryProvider)
            .index
            .tracks
            .any((track) => track.id == targetId)) {
      throw StateError('目标曲目已从曲库移除');
    }
  }

  Future<void> importAndBindLyric(String filePath, {String? targetTrackId}) {
    final targetId = targetTrackId ?? _track?.id;
    return _serialize(() async {
      if (targetId == null) return;
      _checkTarget(targetId);
      if (p.extension(filePath).toLowerCase() != '.lrc') {
        throw const FormatException('请选择 .lrc 歌词文件');
      }
      // Reading validates existence and permissions before persisting the binding.
      final document = await _repository.loadFromFile(filePath);
      if (!ref.mounted) return;
      _checkTarget(targetId);
      await ref
          .read(libraryProvider.notifier)
          .updateTrackCustomLyric(targetId, filePath);
      if (!ref.mounted) return;
      _checkTarget(targetId);
      if (_track?.id != targetId) {
        _set(
          document: state.document,
          isLoading: state.isLoading,
          notice: '已为原曲目绑定歌词文件',
        );
        return;
      }
      if (document.lines.isEmpty) {
        await reloadCurrent();
        return;
      }
      ++_revision;
      _set(
        document: LyricDocument(
          lines: document.lines,
          offsetMs: document.offsetMs,
          sourcePath: filePath,
          isSynced: document.isSynced,
          sourceType: LyricSourceType.customBound,
        ),
        notice: '已绑定歌词文件',
      );
    });
  }

  Future<void> clearCustomLyric({String? targetTrackId}) {
    final targetId = targetTrackId ?? _track?.id;
    return _serialize(() async {
      if (targetId == null) return;
      _checkTarget(targetId);
      await ref
          .read(libraryProvider.notifier)
          .updateTrackCustomLyric(targetId, null);
      if (ref.mounted && _track?.id == targetId) await reloadCurrent();
    });
  }

  Future<void> addLyricDirectory(String directoryPath) => _serialize(() async {
    final path = p.normalize(p.absolute(directoryPath));
    final storage = ref.read(androidSafStorageProvider);
    if (!await Directory(path).exists() &&
        (storage == null || !await storage.canReadDirectory(path))) {
      throw const FileSystemException('歌词文件夹不存在或无法读取');
    }
    if (!ref.mounted) return;
    final directories = {...state.lyricDirectories, path}.toList();
    await _saveDirectories(directories);
  });
  Future<void> removeLyricDirectory(String directoryPath) =>
      _serialize(() async {
        await _saveDirectories(
          state.lyricDirectories.where((p) => p != directoryPath).toList(),
        );
      });
  Future<void> _saveDirectories(List<String> directories) async {
    await _repository.saveLyricDirectories(directories);
    if (!ref.mounted) return;
    _set(directories: directories);
    await reloadCurrent();
  }

  void reportError(Object error) => _set(
    document: state.document,
    isLoading: state.isLoading,
    error: '歌词加载失败，请检查文件或文件夹：$error',
  );
}
