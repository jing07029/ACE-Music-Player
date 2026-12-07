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
  test('new mini preferences default, equality and JSON compatibility', () {
    final legacy = WindowPreferences.fromJson({'borderless': true});
    expect(legacy.minimizeToDesktopWidgetOnMinimize, false);
    expect(legacy.miniWidgetAlwaysOnTop, false);
    final prefs = legacy.copyWith(
      minimizeToDesktopWidgetOnMinimize: true,
      miniWidgetAlwaysOnTop: true,
    );
    expect(WindowPreferences.fromJson(prefs.toJson()), prefs);
    expect(WindowPreferences.fromJson(prefs.toJson()).hashCode, prefs.hashCode);
    expect(prefs, isNot(legacy));
  });
  for (final native in [true, false]) {
    test('minimize enters mini via native=$native and syncs topmost', () async {
      final controller = FakeDesktopWindowController();
      final settings = FakeSettingsRepository()
        ..windowPreferences = const WindowPreferences(
          minimizeToDesktopWidgetOnMinimize: true,
          miniWidgetAlwaysOnTop: true,
        );
      final c = ProviderContainer(
        overrides: [
          settingsRepositoryProvider.overrideWithValue(settings),
          desktopWindowControllerProvider.overrideWithValue(controller),
        ],
      );
      addTearDown(c.dispose);
      addTearDown(controller.minimizeRequests.close);
      final n = c.read(windowProvider.notifier);
      await Future<void>.delayed(Duration.zero);
      expect(
        controller.calls,
        containsAll(['interceptMinimize:true', 'miniTop:true']),
      );
      if (native) {
        controller.minimizeRequests.add(null);
        await Future<void>.delayed(Duration.zero);
      } else {
        await n.minimize();
      }
      expect(c.read(windowProvider).isDesktopMiniMode, true);
      expect(controller.miniAlwaysOnTop, true);
      expect(controller.calls, isNot(contains('minimize')));
      await n.setMiniAlwaysOnTop(false);
      expect(controller.calls.last, 'miniTop:false');
      expect(settings.windowPreferences.miniWidgetAlwaysOnTop, false);
      await n.exitDesktopMiniMode();
      await n.setMinimizeToDesktopWidgetOnMinimize(false);
      expect(controller.calls, contains('interceptMinimize:false'));
      await n.minimize();
      expect(controller.calls.last, 'minimize');
    });
  }
  for (final enabled in [true, false]) {
    for (final native in [true, false]) {
      test('close enabled=$enabled native=$native', () async {
        final settings = FakeSettingsRepository()
          ..windowPreferences = WindowPreferences(
            minimizeToDesktopWidgetOnClose: enabled,
          );
        final controller = FakeDesktopWindowController();
        final c = ProviderContainer(
          overrides: [
            settingsRepositoryProvider.overrideWithValue(settings),
            desktopWindowControllerProvider.overrideWithValue(controller),
          ],
        );
        addTearDown(c.dispose);
        addTearDown(controller.closeRequests.close);
        final n = c.read(windowProvider.notifier);
        await Future<void>.delayed(Duration.zero);
        expect(controller.calls, contains('intercept:$enabled'));
        if (native) {
          controller.closeRequests.add(null);
          await Future<void>.delayed(Duration.zero);
        } else {
          await n.close();
        }
        expect(c.read(windowProvider).isDesktopMiniMode, enabled);
        expect(
          controller.calls,
          contains(enabled ? 'enterMini' : 'forceClose'),
        );
        if (enabled) expect(controller.calls, isNot(contains('forceClose')));
      });
    }
  }
  test(
    'mini exits fullscreen first, restores preferences, drag and force exit',
    () async {
      final settings = FakeSettingsRepository();
      final controller = FakeDesktopWindowController();
      final c = ProviderContainer(
        overrides: [
          settingsRepositoryProvider.overrideWithValue(settings),
          desktopWindowControllerProvider.overrideWithValue(controller),
        ],
      );
      addTearDown(c.dispose);
      addTearDown(controller.closeRequests.close);
      final n = c.read(windowProvider.notifier);
      await n.setMinimizeToDesktopWidgetOnClose(true);
      expect(settings.windowPreferences.minimizeToDesktopWidgetOnClose, true);
      await n.setBorderless(true);
      await n.setAlwaysOnTop(true);
      await n.setFullScreen(true);
      await n.close();
      expect(
        controller.calls.indexOf('fullscreen:false'),
        lessThan(controller.calls.indexOf('enterMini')),
      );
      expect(c.read(windowProvider).preferences.fullScreen, false);
      await n.startMiniDrag();
      await n.exitDesktopMiniMode();
      expect(controller.preferences.borderless, true);
      expect(controller.preferences.alwaysOnTop, true);
      expect(c.read(windowProvider).isDesktopMiniMode, false);
      await n.forceClose();
      expect(
        controller.calls,
        containsAllInOrder(['enterMini', 'dragMini', 'exitMini', 'forceClose']),
      );
    },
  );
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
    expect(
      controller.calls,
      containsAll(['minimize', 'maximize', 'forceClose']),
    );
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
