import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:ace_music_player/core/utils/track_id.dart';
import 'package:ace_music_player/core/utils/duration_formatter.dart';
import 'package:ace_music_player/domain/models/track.dart';
import 'package:ace_music_player/domain/models/library_index.dart';

Track sampleTrack({
  String id = 'one',
  String folder = '中文',
  String title = '歌曲',
}) => Track(
  id: id,
  filePath: '/music/$folder/$title.flac',
  fileName: '$title.flac',
  folderName: folder,
  title: title,
  artist: '歌手、歌手二',
  durationMs: 123456,
  format: 'flac',
  bitrate: 900000,
  coverCachePath: '/cache/cover.png',
  customLyricPath: '/lyrics/歌曲.lrc',
  lastModifiedMs: 100,
);

void main() {
  test('track JSON round trip, value equality and nullable copyWith', () {
    final track = sampleTrack();
    final restored = Track.fromJson(
      jsonDecode(jsonEncode(track.toJson())) as Map<String, dynamic>,
    );
    expect(restored, track);
    expect(restored.hashCode, track.hashCode);
    expect(track.copyWith(), track);
    expect(
      track
          .copyWith(bitrate: null, coverCachePath: null, customLyricPath: null)
          .coverCachePath,
      isNull,
    );
    expect(track.copyWith(customLyricPath: null).customLyricPath, isNull);
    expect(track.copyWith(title: '新歌'), isNot(track));
    expect(track.album, '未知专辑');
  });
  test('index JSON round trip and defensive immutable lists', () {
    final tracks = [sampleTrack()];
    final roots = ['/music'];
    final index = LibraryIndex(
      rootDirectories: roots,
      autoDetectedLyricDirs: ['/music/Lyric'],
      tracks: tracks,
      updatedAtMs: 42,
    );
    roots.clear();
    tracks.clear();
    final restored = LibraryIndex.fromJson(
      jsonDecode(jsonEncode(index.toJson())) as Map<String, dynamic>,
    );
    expect(restored.toJson(), index.toJson());
    expect(restored.tracks, hasLength(1));
    expect(() => restored.tracks.clear(), throwsUnsupportedError);
    expect(() => index.rootDirectories.add('other'), throwsUnsupportedError);
    expect(index.copyWith(tracks: []).tracks, isEmpty);
    expect(index.copyWith().toJson(), index.toJson());
  });
  test(
    'IDs normalize Windows drive and UNC paths across separators and case',
    () {
      expect(
        generateTrackId(r'C:\Music\中文\..\Song.FLAC'),
        generateTrackId('c:/music/song.flac'),
      );
      expect(
        generateTrackId(r'\\Server\Share\Song.mp3'),
        generateTrackId('//server/share/song.mp3'),
      );
      expect(
        generateTrackId('/music/./歌.flac'),
        generateTrackId('/music/歌.flac'),
      );
      expect(
        generateTrackId('/music/A.flac'),
        isNot(generateTrackId('/music/a.flac')),
      );
      expect(generateTrackId('/music/a.flac'), hasLength(64));
    },
  );
  test('duration handles zero, negative, minutes and hours', () {
    expect(formatDuration(-1), '00:00');
    expect(formatDuration(0), '00:00');
    expect(formatDuration(999), '00:00');
    expect(formatDuration(123456), '02:03');
    expect(formatDuration(3599999), '59:59');
    expect(formatDuration(3600000), '1:00:00');
    expect(formatDuration(360000000), '100:00:00');
  });
}
