import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ace_music_player/core/utils/lyric_normalizer.dart';
import 'package:ace_music_player/data/lyrics/lyric_repository_impl.dart';
import 'package:ace_music_player/data/storage/settings_repository_impl.dart';
import 'package:ace_music_player/domain/models/lyric_document.dart';
import 'package:ace_music_player/domain/models/track.dart';

void main() {
  late Directory root;
  late Directory lyrics;
  late SettingsRepositoryImpl settings;
  late LyricRepositoryImpl repository;
  String? embedded;
  const hash = '0123456789abcdef0123456789abcdef';

  Track track(String artist, String title) => Track(
    id: '$artist-$title',
    filePath: p.join(root.path, '$artist - $title.flac'),
    fileName: '$artist - $title.flac',
    folderName: '',
    title: title,
    artist: artist,
    durationMs: 0,
    format: 'flac',
    lastModifiedMs: 0,
  );
  Future<File> write(
    String name, {
    Directory? directory,
    String text = '[00:01]歌词',
  }) => File(p.join((directory ?? lyrics).path, name)).writeAsString(text);

  setUp(() async {
    root = await Directory.systemTemp.createTemp('ace_歌词_');
    lyrics = await Directory(p.join(root.path, 'Lyric')).create();
    SharedPreferences.setMockInitialValues({});
    settings = SettingsRepositoryImpl();
    embedded = null;
    repository = LyricRepositoryImpl(
      settingsRepository: settings,
      embeddedLyricReader: (_) async => embedded,
    );
  });
  tearDown(() async => root.delete(recursive: true));

  test('suffix variants preserve ordinary hyphens', () {
    for (final name in ['Spider-Man', 'A-Lin', 'Part - 2']) {
      expect(stripKugouSuffix(name), name);
      expect(stripKugouSuffix('$name-$hash-123-00000000'), name);
      expect(stripKugouSuffix('$name-$hash-123'), name);
      expect(stripKugouSuffix('$name-0123456789abcdef-1-2'), name);
    }
  });
  test('full-width normalization, parentheticals and artist delimiters', () {
    expect(
      normalizeLyricText(' Ａ－Ｌｉｎ　（Ｌｉｖｅ） ', stripParentheticals: true),
      'alin',
    );
    expect(
      normalizeLyricText(
        'Song [Explicit] (feat. X)',
        stripParentheticals: true,
      ),
      'song',
    );
    expect(extractArtistTokens('周杰伦、费玉清，Ａ＆Ｂ/C×D feat. E ft. F featuring G'), {
      '周杰伦',
      '费玉清',
      'a',
      'b',
      'c',
      'd',
      'e',
      'f',
      'g',
    });
    expect(extractArtistTokens('未知歌手 / unknown artist'), isEmpty);
  });

  test('all source priorities and unreadable custom fallback', () async {
    final song = track('Singer', 'Song');
    final custom = await write('custom.lrc');
    final same = await write('Singer - Song.LRC', directory: root);
    final exact = await write('Singer - Song-$hash-1-2.lrc');
    await write('Singer & Guest - Song.lrc');
    await repository.saveLyricDirectories([lyrics.path]);
    embedded = '[00:01]embedded';
    expect(
      (await repository.resolveForTrack(
        song.copyWith(customLyricPath: custom.path),
      ))?.sourceType,
      LyricSourceType.customBound,
    );
    expect(
      (await repository.resolveForTrack(
        song.copyWith(customLyricPath: p.join(root.path, 'missing')),
      ))?.sourceType,
      LyricSourceType.embedded,
    );
    embedded = null;
    expect(
      (await repository.resolveForTrack(song))?.sourceType,
      LyricSourceType.sameDirectory,
    );
    await same.delete();
    expect(
      (await repository.resolveForTrack(song))?.sourceType,
      LyricSourceType.lyricFolderExact,
    );
    await exact.delete();
    expect(
      (await repository.resolveForTrack(song))?.sourceType,
      LyricSourceType.lyricFolderFuzzy,
    );
  });

  test('Daylight matches each artist and rejects the other artist', () async {
    final maroon = await write('Maroon 5 - Daylight-$hash-111-00000000.lrc');
    final david = await write(
      'David Kushner - Daylight-$hash-222-00000000.lrc',
    );
    Future<LyricDocument?> resolve(String artist) => repository.resolveForTrack(
      track(artist, 'Daylight'),
      additionalSearchDirectories: [lyrics.path],
    );
    expect((await resolve('Maroon 5'))?.sourcePath, maroon.path);
    expect((await resolve('David Kushner'))?.sourcePath, david.path);
    await maroon.delete();
    expect(await resolve('Maroon 5'), isNull);
    expect(
      await repository.resolveForTrack(
        track('Maroon 5', 'Daylight').copyWith(artist: '未知歌手'),
        additionalSearchDirectories: [lyrics.path],
      ),
      isNull,
    );
    expect(
      await repository.resolveForTrack(
        track(
          'Maroon 5',
          'Daylight',
        ).copyWith(fileName: 'David Kushner - Daylight.flac'),
        additionalSearchDirectories: [lyrics.path],
      ),
      isNull,
    );
  });

  test(
    'Chinese multiple artists, relaxed versions and artist containment',
    () async {
      final chinese = await write('周杰伦、费玉清 - 千里之外.lrc');
      await repository.saveLyricDirectories([lyrics.path]);
      expect(
        (await repository.resolveForTrack(track('周杰伦', '千里之外')))?.sourcePath,
        chinese.path,
      );
      await write('Singer - Song (Live).lrc');
      expect(
        (await repository.resolveForTrack(track('Singer', 'Song')))?.sourceType,
        LyricSourceType.lyricFolderFuzzy,
      );
      expect(
        (await repository.resolveForTrack(track('Singer Band', 'Song')))
            ?.sourceType,
        LyricSourceType.lyricFolderFuzzy,
      );
      expect(await repository.resolveForTrack(track('Other', 'Song')), isNull);
    },
  );

  test('title-only requires missing artist and exact title', () async {
    await repository.saveLyricDirectories([lyrics.path]);
    await write('Daylight.lrc');
    expect(
      (await repository.resolveForTrack(track('Maroon 5', 'Daylight')))
          ?.sourceType,
      LyricSourceType.lyricFolderFuzzy,
    );
    expect(
      await repository.resolveForTrack(track('Maroon 5', 'Daylight (Live)')),
      isNull,
    );
    await write('Singer - Other.lrc');
    expect(await repository.resolveForTrack(track('Unknown', 'Other')), isNull);
    expect(await repository.resolveForTrack(track('未知歌手', 'Other')), isNotNull);
  });

  test('normalized complete filename has exact priority', () async {
    await write('Ｄａｙｌｉｇｈｔ.lrc');
    final document = await repository.resolveForTrack(
      track('未知歌手', 'Daylight').copyWith(fileName: 'Daylight.flac'),
      additionalSearchDirectories: [lyrics.path],
    );
    expect(document?.sourceType, LyricSourceType.lyricFolderExact);
  });

  test('recursive directories, filename fallback, same-folder candidates and bad tags', () async {
    final nested = await Directory(p.join(lyrics.path, '子目录')).create();
    final file = await write('Singer - Song.lrc', directory: nested);
    repository = LyricRepositoryImpl(
      settingsRepository: settings,
      embeddedLyricReader: (_) async => throw FormatException('bad tags'),
    );
    final song = track('Singer', 'Song').copyWith(title: 'Incorrect tag');
    expect(
      (await repository.resolveForTrack(
        song,
        additionalSearchDirectories: [
          lyrics.path,
          lyrics.path,
          p.join(root.path, 'missing'),
        ],
      ))?.sourcePath,
      file.path,
    );
    final nearby = await write('Singer - Song-$hash-1.lrc', directory: root);
    expect(
      (await repository.resolveForTrack(track('Singer', 'Song')))?.sourcePath,
      nearby.path,
    );
  });

  test(
    'repository loading, default bad-audio fallback and persisted directories',
    () async {
      expect(await repository.loadLyricDirectories(), isEmpty);
      await repository.saveLyricDirectories([lyrics.path]);
      final reopened = LyricRepositoryImpl(
        settingsRepository: SettingsRepositoryImpl(),
      );
      expect(await reopened.loadLyricDirectories(), [lyrics.path]);
      final file = await write('Singer - Song.lrc', text: '静态中文歌词');
      final loaded = await reopened.loadFromFile(file.path);
      expect(loaded.sourceType, LyricSourceType.customBound);
      expect(loaded.sourcePath, file.path);
      expect(loaded.isSynced, false);
      expect(
        (await reopened.resolveForTrack(track('Singer', 'Song')))
            ?.lines
            .single
            .text,
        '静态中文歌词',
      );
      expect(
        () => reopened.loadFromFile(p.join(root.path, 'absent.lrc')),
        throwsA(isA<FileSystemException>()),
      );
    },
  );
}
