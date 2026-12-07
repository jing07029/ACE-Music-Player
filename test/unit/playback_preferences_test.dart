import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ace_music_player/data/storage/settings_repository_impl.dart';
import 'package:ace_music_player/domain/models/playback_preferences.dart';
import 'package:ace_music_player/domain/models/playback_mode.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'defaults, bounds, persistence round trip and last track removal',
    () async {
      SharedPreferences.setMockInitialValues({});
      final repository = SettingsRepositoryImpl(
        preferencesFactory: SharedPreferences.getInstance,
      );
      final defaults = await repository.loadPlaybackPreferences();
      expect(defaults.volume, 0.8);
      expect(defaults.mode, PlaybackMode.repeatAll);
      expect(defaults.isMuted, false);
      expect(defaults.lastTrackId, isNull);
      await repository.savePlaybackPreferences(
        PlaybackPreferences(
          lastTrackId: '中文歌曲',
          volume: 3,
          isMuted: true,
          mode: PlaybackMode.shuffle,
        ),
      );
      final restored = await repository.loadPlaybackPreferences();
      expect(restored.lastTrackId, '中文歌曲');
      expect(restored.volume, 1);
      expect(restored.isMuted, true);
      expect(restored.mode, PlaybackMode.shuffle);
      await repository.savePlaybackPreferences(PlaybackPreferences(volume: -1));
      expect((await repository.loadPlaybackPreferences()).lastTrackId, isNull);
      expect((await repository.loadPlaybackPreferences()).volume, 0);
      expect(PlaybackPreferences(volume: double.nan).volume, 0.8);
    },
  );
}
