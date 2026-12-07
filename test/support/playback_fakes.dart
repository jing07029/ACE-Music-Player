import 'package:ace_music_player/domain/models/wallpaper_config.dart';
import 'package:ace_music_player/services/wallpaper/wallpaper_service.dart';

import 'dart:async';

import 'package:ace_music_player/domain/models/track.dart';
import 'package:ace_music_player/domain/models/lyric_document.dart';
import 'package:ace_music_player/domain/repositories/lyric_repository.dart';
import 'package:ace_music_player/services/audio/audio_player_service.dart';
import 'package:ace_music_player/domain/repositories/settings_repository.dart';
import 'package:ace_music_player/domain/models/playback_preferences.dart';

class FakeLyricRepository implements LyricRepository {
  List<String> directories = [];
  final calls = <(Track, List<String>)>[];
  LyricDocument? document;
  Future<LyricDocument?> Function(Track)? resolve;
  Object? loadError;
  @override
  Future<LyricDocument?> resolveForTrack(
    Track track, {
    List<String> additionalSearchDirectories = const [],
  }) async {
    calls.add((track, List.of(additionalSearchDirectories)));
    return resolve != null ? resolve!(track) : document;
  }

  @override
  Future<LyricDocument> loadFromFile(
    String filePath, {
    LyricSourceType sourceType = LyricSourceType.customBound,
  }) async {
    if (loadError != null) throw loadError!;
    return document!;
  }

  @override
  Future<List<String>> loadLyricDirectories() async => List.of(directories);
  @override
  Future<void> saveLyricDirectories(List<String> value) async {
    directories = List.of(value);
  }
}

class FakeSettingsRepository implements SettingsRepository {
  List<String> lyricDirectories = [];
  @override
  Future<List<String>> loadLyricDirectories() async =>
      List.of(lyricDirectories);
  @override
  Future<void> saveLyricDirectories(List<String> directories) async {
    lyricDirectories = List.of(directories);
  }

  WallpaperConfig wallpaper = WallpaperConfig.defaults;
  @override
  Future<WallpaperConfig> loadWallpaperConfig() async => wallpaper;
  @override
  Future<void> saveWallpaperConfig(WallpaperConfig config) async {
    wallpaper = config;
  }

  PlaybackPreferences preferences = PlaybackPreferences();
  @override
  Future<PlaybackPreferences> loadPlaybackPreferences() async => preferences;
  @override
  Future<void> savePlaybackPreferences(PlaybackPreferences value) async {
    preferences = value;
  }
}

class FakeAudioPlayerService implements AudioPlayerService {
  final positions = StreamController<Duration>.broadcast(sync: true);
  final durations = StreamController<Duration>.broadcast(sync: true);
  final playing = StreamController<bool>.broadcast(sync: true);
  final completed = StreamController<bool>.broadcast(sync: true);
  final volumes = StreamController<double>.broadcast(sync: true);
  final errors = StreamController<String>.broadcast(sync: true);
  final opened = <String>[];
  Duration? sought;
  double volume = 0;
  bool isPlaying = false;
  bool fail = false;
  int stops = 0;
  @override
  Stream<Duration> get positionStream => positions.stream;
  @override
  Stream<Duration> get durationStream => durations.stream;
  @override
  Stream<bool> get playingStream => playing.stream;
  @override
  Stream<bool> get completedStream => completed.stream;
  @override
  Stream<double> get volumeStream => volumes.stream;
  @override
  Stream<String> get errorStream => errors.stream;
  @override
  Future<void> open(String path, {bool play = true}) async {
    if (fail) throw StateError('Missing file');
    opened.add(path);
    isPlaying = play;
    playing.add(play);
  }

  @override
  Future<void> play() async {
    isPlaying = true;
    playing.add(true);
  }

  @override
  Future<void> pause() async {
    isPlaying = false;
    playing.add(false);
  }

  @override
  Future<void> playOrPause() => isPlaying ? pause() : play();
  @override
  Future<void> seek(Duration value) async {
    sought = value;
    positions.add(value);
  }

  @override
  Future<void> setVolume(double value) async {
    volume = value;
    volumes.add(value);
  }

  @override
  Future<void> stop() async {
    stops++;
    isPlaying = false;
    playing.add(false);
  }

  @override
  Future<void> dispose() async {
    await Future.wait([
      positions.close(),
      durations.close(),
      playing.close(),
      completed.close(),
      volumes.close(),
      errors.close(),
    ]);
  }
}

class FakeWallpaperService implements WallpaperService {
  String importedPath = '/imported/wallpaper.png';
  final colors = <String, int?>{};
  final calls = <String>[];
  final deleted = <String>[];
  @override
  Future<String> importWallpaper(String sourceFilePath) async => importedPath;
  @override
  Future<int?> extractDominantColor(String imagePath) async {
    calls.add(imagePath);
    return colors[imagePath];
  }

  @override
  Future<void> deleteWallpaperFile(String filePath) async {
    deleted.add(filePath);
  }
}
