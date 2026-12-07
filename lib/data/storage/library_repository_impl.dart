import 'dart:async';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../core/utils/track_id.dart';
import '../../domain/models/library_index.dart';
import '../../domain/models/library_scan_progress.dart';
import '../../domain/repositories/library_repository.dart';
import '../scanner/music_library_scanner.dart';
import 'local_json_store.dart';

class LibraryRepositoryImpl implements LibraryRepository {
  LibraryRepositoryImpl({
    this.directory,
    this.scanner = const MusicLibraryScanner(),
  });

  /// Failures are retained for callers to surface; other files still proceed.
  final Map<String, String> deletionErrors = {};
  @override
  Future<LibraryIndex> removeTracks(
    Set<String> trackIds, {
    bool deleteFiles = false,
  }) => _exclusive(() async {
    deletionErrors.clear();
    final old = await loadIndex();
    final excluded = old.excludedFilePaths.toSet();
    for (final track in old.tracks.where((t) => trackIds.contains(t.id))) {
      final key = normalizeTrackPath(p.absolute(track.filePath));
      if (!deleteFiles) {
        excluded.add(key);
      } else {
        try {
          final file = File(track.filePath);
          if (await file.exists()) await file.delete();
        } catch (error) {
          deletionErrors[track.filePath] = error.toString();
          // Keep failed deletions hidden too, so a rescan cannot resurrect them.
          excluded.add(key);
        }
      }
    }
    return _save(
      old.copyWith(
        tracks: old.tracks.where((t) => !trackIds.contains(t.id)).toList(),
        excludedFilePaths: excluded.toList(),
        updatedAtMs: DateTime.now().millisecondsSinceEpoch,
      ),
    );
  });

  final Directory? directory;
  final MusicLibraryScanner scanner;
  Future<Directory>? _resolvedDirectory;
  Future<void> _tail = Future.value();
  Future<Directory> get _storage => _resolvedDirectory ??= directory != null
      ? Future.value(directory)
      : getApplicationSupportDirectory();

  // Serialize mutations so scan and lyric updates cannot overwrite one another.
  Future<T> _exclusive<T>(Future<T> Function() action) {
    final result = _tail.then((_) => action());
    _tail = result.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return result;
  }

  Future<LocalJsonStore> get _store async =>
      LocalJsonStore(p.join((await _storage).path, 'library_index.json'));
  @override
  Future<LibraryIndex> loadIndex() async {
    final json = await (await _store).read();
    if (json == null) return LibraryIndex();
    try {
      return LibraryIndex.fromJson(json);
    } on Object {
      return LibraryIndex();
    }
  }

  Future<LibraryIndex> _save(LibraryIndex index) async {
    await (await _store).write(index.toJson());
    return index;
  }

  Future<LibraryIndex> _scan(
    List<String> roots,
    LibraryIndex old,
    void Function(LibraryScanProgress)? onProgress,
  ) async => _save(
    await scanner.scan(
      roots,
      previousIndex: old,
      cacheDirectory: (await _storage).path,
      onProgress: onProgress,
    ),
  );
  @override
  Future<LibraryIndex> scanDirectories(
    List<String> rootDirectories, {
    void Function(LibraryScanProgress)? onProgress,
  }) => _exclusive(
    () async => _scan(rootDirectories, await loadIndex(), onProgress),
  );
  @override
  Future<LibraryIndex> addDirectory(
    String directoryPath, {
    void Function(LibraryScanProgress)? onProgress,
  }) => _exclusive(() async {
    final old = await loadIndex();
    return _scan([...old.rootDirectories, directoryPath], old, onProgress);
  });
  @override
  Future<LibraryIndex> removeDirectory(String directoryPath) =>
      _exclusive(() async {
        final old = await loadIndex();
        final key = normalizeTrackPath(p.absolute(directoryPath));
        final roots = old.rootDirectories
            .where((r) => normalizeTrackPath(r) != key)
            .toList();
        bool retained(String path) => roots.any((root) {
          final parent = normalizeTrackPath(root);
          final child = normalizeTrackPath(path);
          return parent == child || p.posix.isWithin(parent, child);
        });
        return _save(
          old.copyWith(
            rootDirectories: roots,
            tracks: old.tracks.where((t) => retained(t.filePath)).toList(),
            autoDetectedLyricDirs: old.autoDetectedLyricDirs
                .where(retained)
                .toList(),
            updatedAtMs: DateTime.now().millisecondsSinceEpoch,
          ),
        );
      });
  @override
  Future<LibraryIndex> updateTrackCustomLyric(
    String trackId,
    String? lyricPath,
  ) => _exclusive(() async {
    final old = await loadIndex();
    return _save(
      old.copyWith(
        tracks: [
          for (final track in old.tracks)
            track.id == trackId
                ? track.copyWith(customLyricPath: lyricPath)
                : track,
        ],
        updatedAtMs: DateTime.now().millisecondsSinceEpoch,
      ),
    );
  });
}
