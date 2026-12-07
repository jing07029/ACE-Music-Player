import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ace_music_player/core/utils/library_query.dart';
import 'package:ace_music_player/core/utils/track_id.dart';
import 'package:ace_music_player/domain/models/library_sort.dart';
import 'package:ace_music_player/domain/models/library_index.dart';
import 'package:ace_music_player/data/storage/library_repository_impl.dart';
import 'package:ace_music_player/data/storage/settings_repository_impl.dart';
import 'package:ace_music_player/services/audio/media_kit_audio_player_service.dart';

import 'track_model_test.dart' show sampleTrack;

void main() {
  test('local multiword search covers all metadata, Chinese and case', () {
    final track = sampleTrack().copyWith(
      title: 'Daylight 晴天',
      artist: '周杰伦 Maroon',
      album: 'Album',
      folderName: '中文',
      fileName: 'record.flac',
      format: 'flac',
    );
    for (final query in [
      ' 周杰伦 FLAC ',
      'daylight MAROON',
      'album 中文 record',
      '晴天',
    ]) {
      expect(
        filterAndSortTracks(
          [track],
          query: query,
          sort: const LibrarySortConfig(),
        ),
        [track],
      );
    }
    expect(
      filterAndSortTracks(
        [track],
        query: 'missing',
        sort: const LibrarySortConfig(),
      ),
      isEmpty,
    );
    expect(
      filterAndSortTracks(
        [track],
        folderName: 'other',
        sort: const LibrarySortConfig(),
      ),
      isEmpty,
    );
  });
  test(
    'all six sort fields in both directions with deterministic path ties',
    () {
      final a = sampleTrack(id: 'a').copyWith(
        filePath: '/a.flac',
        title: 'alpha',
        folderName: 'A',
        artist: 'alpha',
        album: 'alpha',
        durationMs: 1,
        lastModifiedMs: 1,
      );
      final b = a.copyWith(
        id: 'b',
        filePath: '/b.flac',
        title: 'Beta',
        folderName: 'B',
        artist: 'Beta',
        album: 'Beta',
        durationMs: 2,
        lastModifiedMs: 2,
      );
      final tie = a.copyWith(
        id: 'tie',
        filePath: '/c.flac',
        title: 'ALPHA',
        artist: 'ALPHA',
        album: 'ALPHA',
      );
      for (final field in LibrarySortField.values) {
        final config = LibrarySortConfig(field: field);
        expect(filterAndSortTracks([b, tie, a], sort: config), [a, tie, b]);
        expect(
          filterAndSortTracks([
            a,
            b,
            tie,
          ], sort: config.copyWith(ascending: false)),
          [b, tie, a],
        );
        expect(LibrarySortConfig.fromJson(config.toJson()), config);
        expect(
          LibrarySortConfig.fromJson(config.toJson()).hashCode,
          config.hashCode,
        );
        expect(LibrarySortField.fromStorageKey(field.storageKey), field);
        expect(field.displayName, isNotEmpty);
      }
      expect(
        LibrarySortConfig.fromJson({'field': 'future', 'ascending': 'bad'}),
        const LibrarySortConfig(),
      );
    },
  );
  test('sort persists and corrupt settings recover defaults', () async {
    SharedPreferences.setMockInitialValues({});
    final repo = SettingsRepositoryImpl();
    const config = LibrarySortConfig(
      field: LibrarySortField.lastModified,
      ascending: false,
    );
    await repo.saveLibrarySortConfig(config);
    expect(await repo.loadLibrarySortConfig(), config);
    await (await SharedPreferences.getInstance()).setString(
      'library.sort',
      'broken',
    );
    expect(await repo.loadLibrarySortConfig(), const LibrarySortConfig());
  });
  test('old JSON loads, excluded paths persist through rescan, disk deletion is real', () async {
    final temp = await Directory.systemTemp.createTemp('ace-query-');
    addTearDown(() => temp.delete(recursive: true));
    final music = await Directory(p.join(temp.path, '中文曲库')).create();
    final file = await File(p.join(music.path, '周杰伦 - 晴天.mp3'))
        .writeAsBytes([0]);
    final other = await File(p.join(music.path, 'Other.mp3')).writeAsBytes([0]);
    final repo = LibraryRepositoryImpl(
      directory: Directory(p.join(temp.path, 'cache')),
    );
    final index = await repo.scanDirectories([music.path]);
    expect(index.tracks.length, 2);
    final oldJson = index.toJson()..remove('excludedFilePaths');
    expect(LibraryIndex.fromJson(oldJson).excludedFilePaths, isEmpty);
    final id = index.tracks.firstWhere((t) => t.filePath == file.path).id;
    final removed = await repo.removeTracks({id});
    expect(removed.excludedFilePaths, contains(normalizeTrackPath(file.path)));
    expect(await file.exists(), true);
    expect((await repo.scanDirectories([music.path])).tracks.length, 1);
    final remaining = (await repo.loadIndex()).tracks.single;
    await repo.removeTracks({remaining.id}, deleteFiles: true);
    expect(await other.exists(), false);
    expect((await repo.loadIndex()).tracks, isEmpty);
    expect((await repo.scanDirectories([music.path])).tracks, isEmpty);
  });
  test(
    'missing file deletion is harmless and other files are still deleted',
    () async {
      final temp = await Directory.systemTemp.createTemp('ace-delete-');
      addTearDown(() => temp.delete(recursive: true));
      final music = await Directory(p.join(temp.path, 'music')).create();
      final first = await File(p.join(music.path, 'first.mp3'))
          .writeAsBytes([0]);
      await File(p.join(music.path, 'second.mp3')).writeAsBytes([0]);
      final repo = LibraryRepositoryImpl(
        directory: Directory(p.join(temp.path, 'cache')),
      );
      final index = await repo.scanDirectories([music.path]);
      await first.delete();
      final removed = await repo.removeTracks(
        index.tracks.map((t) => t.id).toSet(),
        deleteFiles: true,
      );
      expect(removed.tracks, isEmpty);
      expect(repo.deletionErrors, isEmpty);
    },
  );
  test(
    'video diagnostics are ignored while audio and open failures propagate',
    () {
      for (final message in [
        'video decoder failed',
        '[vo] output failed',
        'mjpeg codec not found',
        'attached picture decode failed',
      ]) {
        expect(MediaKitAudioPlayerService.isNonFatalVideoError(message), true);
      }
      for (final message in [
        'audio decoder failed',
        'Audio filter initialized failed!',
        'failed to open video.mp3',
        'failed to load attached.flac',
        'file not found',
        'no audio stream',
      ]) {
        expect(MediaKitAudioPlayerService.isNonFatalVideoError(message), false);
      }
    },
  );
}
