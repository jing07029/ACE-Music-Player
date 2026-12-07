import '../models/playback_preferences.dart';

abstract interface class SettingsRepository {
  Future<PlaybackPreferences> loadPlaybackPreferences();
  Future<void> savePlaybackPreferences(PlaybackPreferences preferences);
}
