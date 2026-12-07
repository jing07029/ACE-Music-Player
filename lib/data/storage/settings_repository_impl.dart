import 'package:shared_preferences/shared_preferences.dart';

import '../../domain/models/playback_mode.dart';
import '../../domain/models/playback_preferences.dart';
import '../../domain/repositories/settings_repository.dart';

class SettingsRepositoryImpl implements SettingsRepository {
  SettingsRepositoryImpl({
    Future<SharedPreferences> Function()? preferencesFactory,
  }) : _factory = preferencesFactory ?? SharedPreferences.getInstance;
  final Future<SharedPreferences> Function() _factory;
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
