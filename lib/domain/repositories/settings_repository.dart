import '../models/library_sort.dart';
import '../models/pure_stage_config.dart';
import '../models/audio_effect_config.dart';
import '../models/window_preferences.dart';
import '../models/wallpaper_config.dart';
import '../models/playback_preferences.dart';

abstract interface class SettingsRepository {
  Future<LibrarySortConfig> loadLibrarySortConfig();
  Future<void> saveLibrarySortConfig(LibrarySortConfig config);
  Future<PureStageConfig> loadPureStageConfig();
  Future<void> savePureStageConfig(PureStageConfig config);
  Future<AudioEffectConfig> loadAudioEffectConfig();
  Future<void> saveAudioEffectConfig(AudioEffectConfig config);
  Future<WindowPreferences> loadWindowPreferences();
  Future<void> saveWindowPreferences(WindowPreferences preferences);
  Future<List<String>> loadLyricDirectories();
  Future<void> saveLyricDirectories(List<String> directories);
  Future<WallpaperConfig> loadWallpaperConfig();
  Future<void> saveWallpaperConfig(WallpaperConfig config);
  Future<PlaybackPreferences> loadPlaybackPreferences();
  Future<void> savePlaybackPreferences(PlaybackPreferences preferences);
}
