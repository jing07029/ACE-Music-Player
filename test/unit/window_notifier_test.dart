import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ace_music_player/domain/models/window_preferences.dart';
import 'package:ace_music_player/presentation/providers/window_provider.dart';
import 'package:ace_music_player/presentation/providers/playback_provider.dart';

import '../support/playback_fakes.dart';

class DelayedWindowSettings extends FakeSettingsRepository {
  final load = Completer<WindowPreferences>();
  @override
  Future<WindowPreferences> loadWindowPreferences() => load.future;
}

void main() {
  test('loads and applies all preferences; actions and persistence', () async {
    final settings = FakeSettingsRepository()
      ..windowPreferences = const WindowPreferences(
        borderless: true,
        fullScreen: true,
        alwaysOnTop: true,
      );
    final controller = FakeDesktopWindowController();
    final c = ProviderContainer(
      overrides: [
        settingsRepositoryProvider.overrideWithValue(settings),
        desktopWindowControllerProvider.overrideWithValue(controller),
      ],
    );
    addTearDown(c.dispose);
    final n = c.read(windowProvider.notifier);
    await Future<void>.delayed(Duration.zero);
    expect(controller.preferences, settings.windowPreferences);
    await n.exitFullScreen();
    expect(settings.windowPreferences.fullScreen, false);
    expect(settings.windowPreferences.borderless, true);
    await n.toggleFullScreen();
    await n.setBorderless(false);
    await n.setAlwaysOnTop(false);
    expect(
      settings.windowPreferences,
      const WindowPreferences(fullScreen: true),
    );
    await n.minimize();
    await n.toggleMaximize();
    expect(c.read(windowProvider).isMaximized, true);
    await n.toggleMaximize();
    await n.close();
    expect(controller.calls, containsAll(['minimize', 'maximize', 'close']));
    expect(c.read(windowProvider).isMaximized, false);
  });
  test('mobile commands safely do nothing', () async {
    final controller = FakeDesktopWindowController(isDesktop: false);
    final settings = FakeSettingsRepository();
    final c = ProviderContainer(
      overrides: [
        settingsRepositoryProvider.overrideWithValue(settings),
        desktopWindowControllerProvider.overrideWithValue(controller),
      ],
    );
    addTearDown(c.dispose);
    final n = c.read(windowProvider.notifier);
    await n.setBorderless(true);
    await n.setFullScreen(true);
    await n.setAlwaysOnTop(true);
    await n.minimize();
    await n.toggleMaximize();
    await n.close();
    await Future<void>.delayed(Duration.zero);
    expect(controller.calls, isEmpty);
    expect(settings.windowPreferences, WindowPreferences.defaults);
    expect(c.read(windowProvider).preferences, WindowPreferences.defaults);
  });
  test('late load does not overwrite rapid window changes', () async {
    final settings = DelayedWindowSettings();
    final controller = FakeDesktopWindowController();
    final c = ProviderContainer(
      overrides: [
        settingsRepositoryProvider.overrideWithValue(settings),
        desktopWindowControllerProvider.overrideWithValue(controller),
      ],
    );
    addTearDown(c.dispose);
    final n = c.read(windowProvider.notifier);
    await Future<void>.delayed(Duration.zero);
    final a = n.setBorderless(true), b = n.setAlwaysOnTop(true);
    settings.load.complete(WindowPreferences.defaults);
    await Future.wait([a, b]);
    expect(
      settings.windowPreferences,
      const WindowPreferences(borderless: true, alwaysOnTop: true),
    );
    expect(controller.preferences, settings.windowPreferences);
  });
}
