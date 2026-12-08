import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ace_music_player/core/utils/library_query.dart';
import 'package:ace_music_player/core/utils/track_id.dart';
import 'package:ace_music_player/domain/models/library_sort.dart';
import 'package:ace_music_player/domain/models/library_index.dart';
import 'package:ace_music_player/domain/models/track.dart';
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
  test('normalizes width, accents, punctuation and traditional Chinese', () {
    final chinese = sampleTrack(title: '晴天')
        .copyWith(artist: '周杰倫', album: '愛');
    final english = sampleTrack(title: "Café — Don't")
        .copyWith(artist: 'Taylor Swift');
    for (final query in [' 周杰伦　晴天 ', '周杰倫 愛', '周杰伦 爱', 'ｆｌａｃ 晴天']) {
      expect(
        filterAndSortTracks(
          [chinese, english],
          query: query,
          sort: LibrarySortConfig.defaults,
        ),
        [chinese],
      );
    }
    for (final query in ['taylorswift', 'dont', 'ＣＡＦÉ', 'taylor dont']) {
      expect(
        filterAndSortTracks(
          [chinese, english],
          query: query,
          sort: LibrarySortConfig.defaults,
        ),
        [english],
      );
    }
    final simplified = chinese.copyWith(artist: '周杰伦', album: '爱');
    expect(
      filterAndSortTracks(
        [simplified],
        query: '周杰倫 愛',
        sort: LibrarySortConfig.defaults,
      ),
      [simplified],
    );
  });

  test('matches pinyin syllables, full pinyin and initials across fields', () {
    final track = sampleTrack(title: '晴天').copyWith(artist: '周杰倫', album: '夜曲');
    for (final query in [
      'zjl',
      'qt',
      'zhoujielun',
      'zhou jie lun',
      'zjl qt',
      'yq',
      'qt yequ',
    ]) {
      expect(
        filterAndSortTracks(
          [track],
          query: query,
          sort: LibrarySortConfig.defaults,
        ),
        [track],
        reason: query,
      );
    }
  });

  test('permits one edit and lower-ranked subsequences', () {
    final daylight = sampleTrack(title: 'Daylight');
    final dash = sampleTrack(title: 'Day-Light');
    final beethoven = sampleTrack(title: 'Beethoven');
    for (final query in [
      'dayligt',
      'dyalight',
      'dayliight',
      'daylixht',
      'dylt',
    ]) {
      expect(
        filterAndSortTracks(
          [daylight],
          query: query,
          sort: LibrarySortConfig.defaults,
        ),
        [daylight],
        reason: query,
      );
    }
    expect(
      filterAndSortTracks(
        [dash],
        query: 'daylight',
        sort: LibrarySortConfig.defaults,
      ),
      [dash],
    );
    expect(
      filterAndSortTracks(
        [beethoven],
        query: 'beethovn',
        sort: LibrarySortConfig.defaults,
      ),
      [beethoven],
    );
    expect(
      filterAndSortTracks(
        [daylight],
        query: 'di',
        sort: LibrarySortConfig.defaults,
      ),
      isEmpty,
    );
  });

  test('ranks title, artist and fuzzy hits and favors an intact phrase', () {
    final exact = sampleTrack(title: 'Daylight');
    final prefix = sampleTrack(title: 'Daylight remix');
    final contains = sampleTrack(title: 'A Daylight');
    final artist = sampleTrack(title: 'Recording').copyWith(artist: 'Daylight');
    final fuzzy = sampleTrack(title: 'Dayligt');
    expect(
      filterAndSortTracks(
        [fuzzy, artist, contains, prefix, exact],
        query: 'daylight',
        sort: const LibrarySortConfig(ascending: false),
      ),
      [exact, prefix, contains, artist, fuzzy],
    );

    final phrase = sampleTrack(title: 'The Love Story');
    final scattered = sampleTrack(title: 'Love Another Story');
    expect(
      filterAndSortTracks(
        [scattered, phrase],
        query: 'love story',
        sort: LibrarySortConfig.defaults,
      ),
      [phrase, scattered],
    );
  });

  test('highlights original UTF-16 ranges and merges overlapping hits', () {
    expect(findSearchHighlightRanges('🎶 Ｄａｙ-Light', 'DAYLIGHT light'), [
      (start: 3, end: 12),
    ]);
    expect(findSearchHighlightRanges('周杰倫與愛', '周杰伦 爱'), [
      (start: 0, end: 3),
      (start: 4, end: 5),
    ]);
    expect(findSearchHighlightRanges("Cafe\u0301 Don't", 'CAFE dont'), [
      (start: 0, end: 5),
      (start: 6, end: 11),
    ]);
    expect(findSearchHighlightRanges('aaaa', 'aaa aa'), [(start: 0, end: 4)]);
    expect(findSearchHighlightRanges('歌手 周杰倫', 'zjl'), [(start: 3, end: 6)]);
    expect(findSearchHighlightRanges('晴天', 'qing tian'), [(start: 0, end: 2)]);
    expect(findSearchHighlightRanges('🎶', 'a'), isEmpty);
    expect(findSearchHighlightRanges('a', ' 　- '), isEmpty);
  });

  test(
    'reuses read-only results and refreshes metadata and track replacements',
    () {
      final original = sampleTrack(title: '晴天').copyWith(artist: '周杰倫');
      final tracks = [original];
      List<Track> search({String query = 'zjl', String? folder}) =>
          filterAndSortTracks(
            tracks,
            query: query,
            folderName: folder,
            sort: LibrarySortConfig.defaults,
          );
      final result = search();
      expect(search(), same(result));
      expect(() => result.clear(), throwsUnsupportedError);
      expect(search(folder: 'missing'), isEmpty);
      tracks[0] = original.copyWith(
        artist: 'Taylor Swift',
        customLyricPath: null,
      );
      expect(search(), isEmpty);
      expect(search(query: 'taylorswift').single, same(tracks[0]));
      tracks[0] = tracks[0].copyWith(durationMs: 42);
      expect(search(query: 'taylorswift').single.durationMs, 42);
      tracks.add(original);
      expect(search(), [original]);
    },
  );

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
