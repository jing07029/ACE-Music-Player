import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:ace_music_player/data/scanner/cover_cache_manager.dart';
import 'package:ace_music_player/data/scanner/metadata_extractor.dart';
import 'package:ace_music_player/data/scanner/music_library_scanner.dart';
import 'package:ace_music_player/data/storage/library_repository_impl.dart';
import 'package:ace_music_player/data/storage/local_json_store.dart';
import 'package:ace_music_player/domain/models/library_index.dart';
import 'package:ace_music_player/domain/models/library_scan_progress.dart';
import 'package:ace_music_player/domain/models/track.dart';

class ForbiddenExtractor extends MetadataExtractor {
  const ForbiddenExtractor();
  @override
  Future<Track> extract(String path, int modified, CoverCacheManager covers) =>
      throw StateError('unchanged tracks must not be parsed');
}

void main() {
  late Directory temp;
  late Directory music;
  late Directory cache;
  setUp(() async {
    temp = await Directory.systemTemp.createTemp('ace_library_');
    music = await Directory(p.join(temp.path, '音乐')).create();
    cache = Directory(p.join(temp.path, 'cache'));
  });
  tearDown(() async => temp.delete(recursive: true));
  Future<File> create(String name) async {
    final file = File(p.join(music.path, name));
    await file.parent.create(recursive: true);
    return file.writeAsString('invalid audio');
  }

  test('recursive formats, Chinese fallback, lyrics, ordering and overlapping root deduplication', () async {
    for (final ext in ['FLAC', 'mp3', 'wav', 'aac', 'm4a', 'ogg', 'opus']) {
      await create(p.join('中文子目录', '歌手、伙伴 - 歌曲 (Live).$ext'));
    }
    await create('Root song.mp3');
    await create('ignored.txt');
    await create(p.join('LyRiC', 'song.lrc'));
    await create(p.join('中文子目录', 'LYRICS', 'song.lrc'));
    final progress = <LibraryScanProgress>[];
    final result = await const MusicLibraryScanner(batchSize: 2).scan(
      [music.path, p.join(music.path, '中文子目录')],
      previousIndex: LibraryIndex(),
      cacheDirectory: cache.path,
      onProgress: progress.add,
    );
    expect(result.tracks, hasLength(8));
    expect(result.autoDetectedLyricDirs, hasLength(2));
    expect(result.tracks.first.folderName, '中文子目录');
    expect(result.tracks.first.title, '歌曲 (Live)');
    expect(result.tracks.first.artist, '歌手、伙伴');
    expect(result.tracks.last.folderName, '音乐');
    expect(
      result.tracks.every((t) => t.durationMs == 0 && t.album == '未知专辑'),
      isTrue,
    );
    expect(
      result.tracks.map((t) => t.format).toSet(),
      containsAll(['flac', 'mp3', 'wav', 'aac', 'm4a', 'ogg', 'opus']),
    );
    expect(progress.last.processedFiles, 8);
    expect(progress.last.addedCount, 8);
    expect(progress.last.totalFiles, 8);
    expect(progress.length, greaterThan(3));
  });
  test('incremental reuse skips extraction, keeps lyrics; modification/deletion and missing covers refresh', () async {
    final file = await create('Artist - Title.mp3');
    final repository = LibraryRepositoryImpl(directory: cache);
    var index = await repository.addDirectory(music.path);
    final id = index.tracks.single.id;
    index = await repository.updateTrackCustomLyric(id, '手动.lrc');
    final events = <LibraryScanProgress>[];
    final reused =
        await const MusicLibraryScanner(extractor: ForbiddenExtractor()).scan(
          [music.path],
          previousIndex: index,
          cacheDirectory: cache.path,
          onProgress: events.add,
        );
    expect(identical(reused.tracks.single, index.tracks.single), isTrue);
    expect(events.last.reusedCount, 1);
    expect(reused.tracks.single.customLyricPath, '手动.lrc');
    final stale = index.copyWith(
      tracks: [
        index.tracks.single.copyWith(
          coverCachePath: p.join(cache.path, 'missing.jpg'),
        ),
      ],
    );
    final restored = await const MusicLibraryScanner().scan(
      [music.path],
      previousIndex: stale,
      cacheDirectory: cache.path,
    );
    expect(restored.tracks.single.coverCachePath, isNull);
    expect(restored.tracks.single.customLyricPath, '手动.lrc');
    await file.setLastModified(
      DateTime.fromMillisecondsSinceEpoch(
        index.tracks.single.lastModifiedMs + 5000,
      ),
    );
    index = await repository.scanDirectories([music.path]);
    expect(
      index.tracks.single.lastModifiedMs,
      isNot(reused.tracks.single.lastModifiedMs),
    );
    expect(index.tracks.single.customLyricPath, '手动.lrc');
    index = await repository.updateTrackCustomLyric(id, null);
    expect(index.tracks.single.customLyricPath, isNull);
    await file.delete();
    index = await repository.scanDirectories([
      music.path,
    ], onProgress: events.add);
    expect(index.tracks, isEmpty);
    expect(events.last.removedCount, 1);
    expect(events.last.processedFiles, 0);
  });
  test('repository persists, deduplicates roots, removes roots and preserves overlapping child', () async {
    await create('root.mp3');
    await create(p.join('child', 'song.mp3'));
    final repository = LibraryRepositoryImpl(directory: cache);
    await repository.addDirectory(music.path);
    var index = await repository.addDirectory(p.join(music.path, '.'));
    expect(index.rootDirectories, hasLength(1));
    await repository.addDirectory(p.join(music.path, 'child'));
    index = await repository.removeDirectory(music.path);
    expect(index.tracks.single.fileName, 'song.mp3');
    expect(
      (await LibraryRepositoryImpl(directory: cache).loadIndex()).toJson(),
      index.toJson(),
    );
    await expectLater(
      repository.addDirectory(p.join(temp.path, 'nonexistent')),
      throwsA(isA<FileSystemException>()),
    );
    expect((await repository.loadIndex()).toJson(), index.toJson());
    index = await repository.removeDirectory(p.join(music.path, 'child'));
    expect(index.tracks, isEmpty);
    expect(index.rootDirectories, isEmpty);
  });
  test(
    'failed writes preserve JSON and corrupt or invalid indexes raise errors',
    () async {
      final store = LocalJsonStore(p.join(cache.path, 'library_index.json'));
      expect(await store.read(), isNull);
      await store.write({'中文': '音乐'});
      await store.write({'version': 2});
      expect(await store.read(), {'version': 2});
      await expectLater(
        store.write({'invalid': Object()}),
        throwsA(isA<JsonUnsupportedObjectError>()),
      );
      expect(await store.read(), {'version': 2});
      expect(
        await cache
            .list()
            .where((entry) => entry.path.endsWith('.tmp'))
            .toList(),
        isEmpty,
      );
      await File(store.filePath).writeAsString('{broken');
      await expectLater(store.read(), throwsA(isA<LocalJsonReadException>()));
      await File(store.filePath).writeAsString('[]');
      await expectLater(store.read(), throwsA(isA<LocalJsonReadException>()));
      await File(store.filePath).writeAsString('{"tracks":42}');
      await expectLater(
        LibraryRepositoryImpl(directory: cache).loadIndex(),
        throwsA(isA<LocalJsonReadException>()),
      );
    },
  );
  test('cover hashes deduplicate by bytes, recognize image types and survive reuse', () async {
    final manager = CoverCacheManager(cache.path);
    final png = [137, 80, 78, 71, 13, 10, 26, 10];
    final first = await manager.cache(png);
    final modified = (await File(first).stat()).modified;
    expect(await manager.cache(png), first);
    expect((await File(first).stat()).modified, modified);
    expect(p.extension(first), '.png');
    expect(
      p.extension(await manager.cache(utf8.encode('RIFF0000WEBPdata'))),
      '.webp',
    );
    expect(p.extension(await manager.cache([255, 216, 255])), '.jpg');
    expect(
      p.extension(await manager.cache([1], mimeType: 'image/png')),
      '.png',
    );
    expect(await Directory(p.join(cache.path, 'covers')).list().length, 4);
  });
  test('valid WAV extracts real duration and bitrate in background', () async {
    // One second of mono 8-bit PCM, 8000 Hz.
    final data = ByteData(8044);
    void text(int offset, String value) {
      for (var i = 0; i < value.length; i++) {
        data.setUint8(offset + i, value.codeUnitAt(i));
      }
    }

    text(0, 'RIFF');
    data.setUint32(4, 8036, Endian.little);
    text(8, 'WAVE');
    text(12, 'fmt ');
    data.setUint32(16, 16, Endian.little);
    data.setUint16(20, 1, Endian.little);
    data.setUint16(22, 1, Endian.little);
    data.setUint32(24, 8000, Endian.little);
    data.setUint32(28, 8000, Endian.little);
    data.setUint16(32, 1, Endian.little);
    data.setUint16(34, 8, Endian.little);
    text(36, 'data');
    data.setUint32(40, 8000, Endian.little);
    await File(p.join(music.path, 'Artist - Real.wav'))
        .writeAsBytes(data.buffer.asUint8List());
    final index = await LibraryRepositoryImpl(directory: cache)
        .addDirectory(music.path);
    expect(index.tracks.single.durationMs, 1000);
    expect(index.tracks.single.bitrate, 64000);
  });
  test(
    'FLAC tags override filename independently and embedded covers deduplicate',
    () async {
      List<int> uint32(int n, [Endian endian = Endian.big]) =>
          (ByteData(4)..setUint32(0, n, endian)).buffer.asUint8List();
      List<int> block(int type, List<int> data) => [
        type,
        (data.length >> 16) & 255,
        (data.length >> 8) & 255,
        data.length & 255,
        ...data,
      ];
      final stream = ByteData(34)
        ..setUint64(10, (44100 << 44) | (15 << 36) | 88200);
      final comments = ['TITLE=内嵌标题', 'ARTIST= ', 'ALBUM=内嵌专辑'];
      final vorbis = [
        0,
        0,
        0,
        0,
        ...uint32(comments.length, Endian.little),
        for (final value in comments) ...[
          ...uint32(utf8.encode(value).length, Endian.little),
          ...utf8.encode(value),
        ],
      ];
      final image = [137, 80, 78, 71, 13, 10, 26, 10];
      final mime = utf8.encode('image/png');
      final picture = [
        ...uint32(3),
        ...uint32(mime.length),
        ...mime,
        ...uint32(0),
        ...uint32(1),
        ...uint32(1),
        ...uint32(24),
        ...uint32(0),
        ...uint32(image.length),
        ...image,
      ];
      final bytes = [
        ...utf8.encode('fLaC'),
        ...block(0, stream.buffer.asUint8List()),
        ...block(4, vorbis),
        ...block(134, picture),
      ];
      for (final name in ['原歌手 - 文件名.flac', 'Another - File.flac']) {
        await File(p.join(music.path, name)).writeAsBytes(bytes);
      }
      final index = await LibraryRepositoryImpl(directory: cache)
          .addDirectory(music.path);
      expect(index.tracks.map((t) => t.title), everyElement('内嵌标题'));
      expect(index.tracks.map((t) => t.album), everyElement('内嵌专辑'));
      expect(index.tracks.map((t) => t.artist).toSet(), {'原歌手', 'Another'});
      expect(index.tracks.map((t) => t.durationMs), everyElement(2000));
      expect(index.tracks.first.coverCachePath, isNotNull);
      expect(
        index.tracks.first.coverCachePath,
        index.tracks.last.coverCachePath,
      );
      expect(
        await File(index.tracks.first.coverCachePath!).readAsBytes(),
        image,
      );
    },
  );
  test(
    'isolate excludes a non-sendable progress callback from its payload',
    () async {
      await create('Song.mp3');
      final port = ReceivePort();
      addTearDown(port.close);
      final progress = <LibraryScanProgress>[];
      final index = await const MusicLibraryScanner().scan(
        [music.path],
        previousIndex: LibraryIndex(),
        cacheDirectory: cache.path,
        onProgress: (value) {
          // ReceivePort cannot cross isolate boundaries; UI callbacks may hold
          // similarly non-sendable objects.
          port.sendPort.send(value.processedFiles);
          progress.add(value);
        },
      );
      expect(index.tracks, hasLength(1));
      expect(progress.last.processedFiles, 1);
    },
  );
}
