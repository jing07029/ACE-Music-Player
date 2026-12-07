import '../../domain/models/library_sort.dart';
import '../../domain/models/pure_stage_config.dart';
import '../../domain/models/audio_effect_config.dart';
import '../../domain/models/window_preferences.dart';

import 'dart:convert';

import '../../domain/models/wallpaper_config.dart';

import 'package:shared_preferences/shared_preferences.dart';

import '../../domain/models/playback_mode.dart';
import '../../domain/models/playback_preferences.dart';
import '../../domain/repositories/settings_repository.dart';

class SettingsRepositoryImpl implements SettingsRepository {
  SettingsRepositoryImpl({
    Future<SharedPreferences> Function()? preferencesFactory,
  }) : _factory = preferencesFactory ?? SharedPreferences.getInstance;
  final Future<SharedPreferences> Function() _factory;
  @override
  Future<List<String>> loadLyricDirectories() async => List<String>.of(
    (await _factory()).getStringList('lyrics.directories') ?? [],
  );

  @override
  Future<void> saveLyricDirectories(List<String> directories) async {
    if (!await (await _factory()).setStringList(
      'lyrics.directories',
      directories,
    )) {
      throw StateError('歌词目录保存失败');
    }
  }

  @override
  Future<WallpaperConfig> loadWallpaperConfig() async {
    try {
      final raw = (await _factory()).getString('wallpaper.config');
      return raw == null
          ? WallpaperConfig.defaults
          : WallpaperConfig.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return WallpaperConfig.defaults;
    }
  }

  @override
  Future<void> saveWallpaperConfig(WallpaperConfig config) async {
    if (!await (await _factory()).setString(
      'wallpaper.config',
      jsonEncode(config.toJson()),
    )) {
      throw StateError('壁纸设置保存失败');
    }
  }

  @override
  Future<AudioEffectConfig> loadAudioEffectConfig() async {
    try {
      final raw = (await _factory()).getString('audio.effects');
      return raw == null
          ? AudioEffectConfig.defaults
          : AudioEffectConfig.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return AudioEffectConfig.defaults;
    }
  }

  @override
  Future<void> saveAudioEffectConfig(AudioEffectConfig config) async {
    if (!await (await _factory()).setString(
      'audio.effects',
      jsonEncode(config.toJson()),
    )) {
      throw StateError('设置保存失败');
    }
  }

  @override
  Future<WindowPreferences> loadWindowPreferences() async {
    try {
      final raw = (await _factory()).getString('window.preferences');
      return raw == null
          ? WindowPreferences.defaults
          : WindowPreferences.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return WindowPreferences.defaults;
    }
  }

  @override
  Future<void> saveWindowPreferences(WindowPreferences preferences) async {
    if (!await (await _factory()).setString(
      'window.preferences',
      jsonEncode(preferences.toJson()),
    )) {
      throw StateError('设置保存失败');
    }
  }

  @override
  Future<PureStageConfig> loadPureStageConfig() async {
    try {
      final raw = (await _factory()).getString('pureStage.config');
      return raw == null
          ? PureStageConfig.defaults
          : PureStageConfig.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return PureStageConfig.defaults;
    }
  }

  @override
  Future<void> savePureStageConfig(PureStageConfig config) async {
    if (!await (await _factory()).setString(
      'pureStage.config',
      jsonEncode(config.toJson()),
    )) {
      throw StateError('听歌舞台设置保存失败');
    }
  }

  @override
  Future<LibrarySortConfig> loadLibrarySortConfig() async {
    try {
      final raw = (await _factory()).getString('library.sort');
      return raw == null
          ? const LibrarySortConfig()
          : LibrarySortConfig.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return const LibrarySortConfig();
    }
  }

  @override
  Future<void> saveLibrarySortConfig(LibrarySortConfig config) async {
    if (!await (await _factory()).setString(
      'library.sort',
      jsonEncode(config.toJson()),
    )) {
      throw StateError('曲库排序保存失败');
    }
  }

  static const _key = 'playback.';
  @override
  Future<PlaybackPreferences> loadPlaybackPreferences() async {
    final prefs = await _factory();
    return PlaybackPreferences(
      lastTrackId: prefs.getString('${_key}lastTrackId'),
      volume: prefs.getDouble('${_key}volume') ?? 0.8,
      isMuted: prefs.getBool('${_key}isMuted') ?? false,
      mode: PlaybackMode.fromStorageKey(prefs.getString('${_key}mode')),
    );
  }

  @override
  Future<void> savePlaybackPreferences(PlaybackPreferences preferences) async {
    final prefs = await _factory();
    if (preferences.lastTrackId == null) {
      await prefs.remove('${_key}lastTrackId');
    } else {
      await prefs.setString('${_key}lastTrackId', preferences.lastTrackId!);
    }
    await prefs.setDouble('${_key}volume', preferences.volume);
    await prefs.setBool('${_key}isMuted', preferences.isMuted);
    await prefs.setString('${_key}mode', preferences.mode.storageKey);
  }
}
