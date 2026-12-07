import '../models/wallpaper_config.dart';
import '../models/playback_preferences.dart';

abstract interface class SettingsRepository {
  Future<WallpaperConfig> loadWallpaperConfig();
  Future<void> saveWallpaperConfig(WallpaperConfig config);
  Future<PlaybackPreferences> loadPlaybackPreferences();
  Future<void> savePlaybackPreferences(PlaybackPreferences preferences);
}
