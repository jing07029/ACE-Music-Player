import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ace_music_player/domain/models/wallpaper_config.dart';
import 'package:ace_music_player/domain/models/library_index.dart';
import 'package:ace_music_player/presentation/providers/wallpaper_provider.dart';
import 'package:ace_music_player/presentation/providers/playback_provider.dart';
import 'package:ace_music_player/presentation/providers/library_provider.dart';

import '../support/playback_fakes.dart';
import '../widget/app_smoke_test.dart' show MemoryLibraryRepository;
import 'track_model_test.dart' show sampleTrack;
import 'playback_notifier_test.dart' show flush;

class DelayedWallpaperService extends FakeWallpaperService {
  final pending = <String, Completer<int?>>{};
  @override
  Future<int?> extractDominantColor(String path) =>
      (pending[path] ??= Completer<int?>()).future;
}

void main() {
  late ProviderContainer container;
  late FakeSettingsRepository settings;
  late FakeWallpaperService service;
  late FakeAudioPlayerService audio;
  void setup({FakeWallpaperService? custom}) {
    settings = FakeSettingsRepository();
    service = custom ?? FakeWallpaperService();
    audio = FakeAudioPlayerService();
    container = ProviderContainer(
      overrides: [
        settingsRepositoryProvider.overrideWithValue(settings),
        wallpaperServiceProvider.overrideWithValue(service),
        audioPlayerServiceProvider.overrideWithValue(audio),
        libraryRepositoryProvider.overrideWithValue(
          MemoryLibraryRepository(LibraryIndex()),
        ),
      ],
    );
  }

  tearDown(() async {
    container.dispose();
    await audio.dispose();
  });
  test('startup loads valid saved configuration', () async {
    setup();
    settings.wallpaper = WallpaperConfig(
      blurSigma: 24,
      scrimOpacity: 0.7,
      accentColorValue: 0xFFAABBCC,
    );
    container.read(wallpaperProvider);
    await flush();
    expect(container.read(wallpaperProvider).config, settings.wallpaper);
    expect(
      container.read(wallpaperProvider).effectiveAccentColorValue,
      0xFFAABBCC,
    );
  });
  test('a user adjustment before loading completes is preserved', () async {
    setup();
    settings.wallpaper = WallpaperConfig(blurSigma: 25);
    final n = container.read(wallpaperProvider.notifier);
    await n.setBlurSigma(3);
    await flush();
    expect(container.read(wallpaperProvider).config.blurSigma, 3);
    expect(settings.wallpaper.blurSigma, 3);
  });
  test(
    'startup loads config and missing custom wallpaper falls back',
    () async {
      setup();
      settings.wallpaper = WallpaperConfig(
        mode: WallpaperMode.customImage,
        imagePath: '/missing.png',
        blurSigma: 8,
      );
      container.read(wallpaperProvider);
      await flush();
      expect(
        container.read(wallpaperProvider).config.mode,
        WallpaperMode.defaultGradient,
      );
      expect(container.read(wallpaperProvider).config.blurSigma, 8);
    },
  );
  test(
    'imports, persists adjustments, manual color, clears and resets',
    () async {
      setup();
      container.read(wallpaperProvider);
      await flush();
      final n = container.read(wallpaperProvider.notifier);
      await n.importCustomWallpaper('/source.png');
      expect(settings.wallpaper.mode, WallpaperMode.customImage);
      expect(settings.wallpaper.imagePath, service.importedPath);
      await Future.wait([n.setBlurSigma(2), n.setScrimOpacity(0.7)]);
      expect(settings.wallpaper.blurSigma, 2);
      expect(settings.wallpaper.scrimOpacity, 0.7);
      await n.setAccentColor(0xFFABCDEF);
      expect(
        container.read(wallpaperProvider).effectiveAccentColorValue,
        0xFFABCDEF,
      );
      await n.clearCustomWallpaper();
      expect(service.deleted, [service.importedPath]);
      await n.resetDefaults();
      expect(settings.wallpaper, WallpaperConfig.defaults);
    },
  );
  test(
    'dynamic cover colors cached and disabled/manual precedence respected',
    () async {
      setup();
      service.colors.addAll({'a': 0xFF112233, 'b': 0xFF445566});
      container.read(wallpaperProvider);
      await flush();
      final player = container.read(playbackProvider.notifier);
      for (final path in ['a', 'b', 'a']) {
        await player.playTrack(sampleTrack().copyWith(coverCachePath: path));
        await flush();
        expect(
          container.read(wallpaperProvider).effectiveAccentColorValue,
          service.colors[path],
        );
      }
      expect(service.calls.where((s) => s == 'a').length, 1);
      final n = container.read(wallpaperProvider.notifier);
      await n.setAccentColor(0xFFAABBCC);
      await n.setEnableDynamicCoverTint(false);
      expect(
        container.read(wallpaperProvider).effectiveAccentColorValue,
        0xFFAABBCC,
      );
    },
  );
  test('slow old cover cannot overwrite the latest selection', () async {
    final delayed = DelayedWallpaperService();
    setup(custom: delayed);
    container.read(wallpaperProvider);
    await flush();
    final player = container.read(playbackProvider.notifier);
    await player.playTrack(sampleTrack().copyWith(coverCachePath: 'old'));
    await flush();
    await player.playTrack(sampleTrack().copyWith(coverCachePath: 'new'));
    await flush();
    delayed.pending['new']!.complete(0xFFABCDEF);
    await flush();
    delayed.pending['old']!.complete(0xFF111111);
    await flush();
    expect(
      container.read(wallpaperProvider).effectiveAccentColorValue,
      0xFFABCDEF,
    );
  });
}
