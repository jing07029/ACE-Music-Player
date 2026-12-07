import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ace_music_player/domain/models/wallpaper_config.dart';
import 'package:ace_music_player/data/storage/settings_repository_impl.dart';

void main() {
  test('defaults, bounds, invalid numbers and mode storage', () {
    final c = WallpaperConfig.defaults;
    expect(c.mode, WallpaperMode.defaultGradient);
    expect(c.blurSigma, 14);
    expect(c.scrimOpacity, 0.48);
    expect(c.enableDynamicCoverTint, isTrue);
    expect(WallpaperConfig(blurSigma: -1, scrimOpacity: 1).blurSigma, 0);
    expect(WallpaperConfig(blurSigma: 99, scrimOpacity: -1).scrimOpacity, 0.15);
    expect(WallpaperConfig(blurSigma: 99).blurSigma, 32);
    expect(WallpaperConfig(scrimOpacity: 99).scrimOpacity, 0.8);
    expect(WallpaperConfig(blurSigma: double.nan).blurSigma, 14);
    for (final mode in WallpaperMode.values) {
      expect(WallpaperMode.fromStorageKey(mode.storageKey), mode);
      expect(mode.displayName, isNotEmpty);
    }
    expect(WallpaperMode.fromStorageKey('future-mode'), c.mode);
  });
  test('JSON round trip and nullable copy fields', () {
    final c = WallpaperConfig(
      mode: WallpaperMode.customImage,
      imagePath: '/壁纸/风景.png',
      blurSigma: 20,
      scrimOpacity: 0.6,
      accentColorValue: 0xFFAABBCC,
      enableDynamicCoverTint: false,
    );
    final copy = WallpaperConfig.fromJson(
      jsonDecode(jsonEncode(c.toJson())) as Map<String, dynamic>,
    );
    expect(copy, c);
    expect(copy.hashCode, c.hashCode);
    expect(c.copyWith(), c);
    expect(
      c.copyWith(imagePath: null, accentColorValue: null).imagePath,
      isNull,
    );
    expect(c.copyWith(accentColorValue: null).accentColorValue, isNull);
    expect(
      WallpaperConfig.fromJson({'blurSigma': 100, 'scrimOpacity': -1})
          .blurSigma,
      32,
    );
  });
  test('settings persistence and corruption recovery', () async {
    SharedPreferences.setMockInitialValues({});
    final repository = SettingsRepositoryImpl();
    final config = WallpaperConfig(imagePath: '/中文.png', blurSigma: 7);
    await repository.saveWallpaperConfig(config);
    expect(await repository.loadWallpaperConfig(), config);
    final prefs = await SharedPreferences.getInstance();
    for (final corrupt in ['{', '[]', '{"blurSigma":"bad"}', '{"mode":42}']) {
      await prefs.setString('wallpaper.config', corrupt);
      expect(await repository.loadWallpaperConfig(), WallpaperConfig.defaults);
    }
  });
}
