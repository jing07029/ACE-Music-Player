import 'dart:io';
import 'dart:isolate';

import 'package:path/path.dart' as p;

import '../../core/constants/supported_formats.dart';
import '../../core/utils/track_id.dart';
import '../../domain/models/library_index.dart';
import '../../domain/models/library_scan_progress.dart';
import '../../domain/models/track.dart';
import 'cover_cache_manager.dart';
import 'metadata_extractor.dart';

// Keep the isolate closure in its own scope: it must never capture a UI
// progress callback or repository state from scan().
Future<List<Track>> _extractBatch(
  MetadataExtractor reader,
  List<(String, int)> batch,
  String cacheDirectory,
) => Isolate.run(() async {
  final covers = CoverCacheManager(cacheDirectory);
  return [
    for (final item in batch) await reader.extract(item.$1, item.$2, covers),
  ];
});

class MusicLibraryScanner {
  const MusicLibraryScanner({
    this.extractor = const MetadataExtractor(),
    this.batchSize = 16,
  }) : assert(batchSize > 0);
  final MetadataExtractor extractor;
  final int batchSize;

  Future<LibraryIndex> scan(
    List<String> rootDirectories, {
    required LibraryIndex previousIndex,
    required String cacheDirectory,
    void Function(LibraryScanProgress)? onProgress,
  }) async {
    final roots = <String, String>{};
    for (final root in rootDirectories) {
      final absolute = p.normalize(p.absolute(root));
      roots[normalizeTrackPath(absolute)] = absolute;
    }
    final excluded = previousIndex.excludedFilePaths
        .map((path) => normalizeTrackPath(p.absolute(path)))
        .toSet();
    final files = <String, (String, int)>{};
    final lyrics = <String, String>{};
    // Do not follow links, avoiding cycles and duplicate directory trees.
    Future<void> visit(Directory directory) async {
      await for (final entity in directory.list(followLinks: false)) {
        if (entity is Directory) {
          final name = p.basename(entity.path).toLowerCase();
          if (name == 'lyric' || name == 'lyrics') {
            lyrics[normalizeTrackPath(entity.path)] = entity.path;
          }
          await visit(entity);
        } else if (entity is File &&
            supportedAudioExtensions.contains(
              p.extension(entity.path).toLowerCase(),
            )) {
          if (excluded.contains(normalizeTrackPath(entity.path))) continue;
          final stat = await entity.stat();
          if (stat.type == FileSystemEntityType.file) {
            files[normalizeTrackPath(entity.path)] = (
              entity.path,
              stat.modified.millisecondsSinceEpoch,
            );
          }
        }
      }
    }

    for (final root in roots.values) {
      // Surface inaccessible/missing roots instead of persisting a partial scan
      // that would silently erase the user's cached tracks.
      await visit(Directory(root));
    }
    final old = {
      for (final t in previousIndex.tracks) normalizeTrackPath(t.filePath): t,
    };
    final tracks = <Track>[];
    final pending = <(String, int)>[];
    var reused = 0;
    var added = 0;
    final removed = old.keys.where((key) => !files.containsKey(key)).length;
    void report(String name) => onProgress?.call(
      LibraryScanProgress(
        totalFiles: files.length,
        processedFiles: tracks.length,
        currentFileName: name,
        addedCount: added,
        reusedCount: reused,
        removedCount: removed,
      ),
    );
    report('');
    for (final entry in files.entries) {
      final cached = old[entry.key];
      if (cached != null &&
          cached.lastModifiedMs == entry.value.$2 &&
          (cached.coverCachePath == null ||
              await File(cached.coverCachePath!).exists())) {
        tracks.add(cached);
        reused++;
      } else {
        pending.add(entry.value);
      }
    }
    report('');
    for (var start = 0; start < pending.length; start += batchSize) {
      final batch = pending.skip(start).take(batchSize).toList();
      final extracted = await _extractBatch(extractor, batch, cacheDirectory);
      for (final track in extracted) {
        final previous = old[normalizeTrackPath(track.filePath)];
        tracks.add(track.copyWith(customLyricPath: previous?.customLyricPath));
        if (previous == null) added++;
      }
      report(p.basename(batch.last.$1));
    }
    tracks.sort((a, b) {
      final folder = a.folderName.compareTo(b.folderName);
      if (folder != 0) return folder;
      final title = a.title.compareTo(b.title);
      return title != 0
          ? title
          : normalizeTrackPath(a.filePath)
                .compareTo(normalizeTrackPath(b.filePath));
    });
    return LibraryIndex(
      rootDirectories: roots.values.toList(),
      autoDetectedLyricDirs: lyrics.values.toList()..sort(),
      tracks: tracks,
      excludedFilePaths: excluded.toList(),
      updatedAtMs: DateTime.now().millisecondsSinceEpoch,
    );
  }
}
