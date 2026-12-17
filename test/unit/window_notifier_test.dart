import 'package:ace_music_player/domain/models/library_index.dart';
import 'package:ace_music_player/presentation/providers/library_provider.dart';

import '../widget/app_smoke_test.dart' show MemoryLibraryRepository;
import 'playback_notifier_test.dart' show flush;

import 'package:ace_music_player/core/platform/platform_service.dart';

import '../unit/track_model_test.dart' show sampleTrack;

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

class OrderedStopAudio extends FakeAudioPlayerService {
  OrderedStopAudio(this.calls);
  final List<String> calls;
  @override
  Future<void> stop() async {
    calls.add('stop');
    await super.stop();
  }
}

class HangingStopAudio extends FakeAudioPlayerService {
  @override
  Future<void> stop() => Completer<void>().future;
}

void main() {
  test('unsupported mini capability uses normal desktop minimize', () async {
    final controller = FakeDesktopWindowController(supportsDesktopMini: false);
    final settings = FakeSettingsRepository()
      ..windowPreferences = const WindowPreferences(
        minimizeToDesktopWidgetOnMinimize: true,
      );
    final c = ProviderContainer.test(
      overrides: [
        settingsRepositoryProvider.overrideWithValue(settings),
        desktopWindowControllerProvider.overrideWithValue(controller),
      ],
    );
    final notifier = c.read(windowProvider.notifier);
    await Future<void>.delayed(Duration.zero);
    await notifier.minimize();
    await notifier.enterDesktopMiniMode();
    expect(controller.calls, ['apply', 'intercept:false', 'minimize']);
    expect(c.read(windowProvider).isDesktopMiniMode, false);
  });

  testWidgets(
    'forceClose persists the latest volume within the debounce window',
    (tester) async {
      final settings = FakeSettingsRepository();
      final controller = FakeDesktopWindowController();
      final audio = OrderedStopAudio(controller.calls);
      final c = ProviderContainer.test(
        overrides: [
          audioPlayerServiceProvider.overrideWithValue(audio),
          settingsRepositoryProvider.overrideWithValue(settings),
          desktopWindowControllerProvider.overrideWithValue(controller),
          libraryRepositoryProvider.overrideWithValue(
            MemoryLibraryRepository(LibraryIndex()),
          ),
        ],
      );
      addTearDown(audio.dispose);
      final playback = c.read(playbackProvider.notifier);
      final window = c.read(windowProvider.notifier);
      await tester.pump();
      await playback.setVolume(0.47);
      expect(settings.playbackSaves, isEmpty);
      await window.forceClose();
      expect(settings.playbackSaves.single.volume, 0.47);
      expect(controller.calls, containsAllInOrder(['stop', 'forceClose']));
      await tester.pump(const Duration(milliseconds: 350));
      expect(settings.playbackSaves, hasLength(1));
    },
  );

  testWidgets('force close proceeds after 300ms audio timeout', (tester) async {
    final windows = FakeDesktopWindowController();
    final audio = HangingStopAudio();
    final c = ProviderContainer(
      overrides: [
        desktopWindowControllerProvider.overrideWithValue(windows),
        audioPlayerServiceProvider.overrideWithValue(audio),
        settingsRepositoryProvider.overrideWithValue(FakeSettingsRepository()),
      ],
    );
    final n = c.read(windowProvider.notifier);
    await tester.pump();
    final close = n.forceClose();
    await tester.pump();
    expect(windows.calls, isNot(contains('forceClose')));
    await tester.pump(const Duration(milliseconds: 300));
    await close;
    expect(windows.calls.last, 'forceClose');
    c.dispose();
    await audio.dispose();
  });
  test(
    'tray actions restore, transport, toggle mini and stop before quit',
    () async {
      final windows = FakeDesktopWindowController();
      final audio = OrderedStopAudio(windows.calls);
      final c = ProviderContainer(
        overrides: [
          desktopWindowControllerProvider.overrideWithValue(windows),
          libraryRepositoryProvider.overrideWithValue(
            MemoryLibraryRepository(
              LibraryIndex(
                tracks: [
                  sampleTrack(),
                  sampleTrack().copyWith(id: 'second'),
                ],
              ),
            ),
          ),
          audioPlayerServiceProvider.overrideWithValue(audio),
          settingsRepositoryProvider.overrideWithValue(
            FakeSettingsRepository(),
          ),
        ],
      );
      final n = c.read(windowProvider.notifier);
      await Future<void>.delayed(Duration.zero);
      c.read(playbackProvider);
      await flush();
      final first = sampleTrack();
      final second = first.copyWith(id: 'second');
      await c
          .read(playbackProvider.notifier)
          .playTrack(first, queue: [first, second]);
      windows.trayActions.add(TrayAction.togglePlayPause);
      await Future<void>.delayed(Duration.zero);
      expect(audio.isPlaying, false);
      windows.trayActions.add(TrayAction.nextTrack);
      await Future<void>.delayed(Duration.zero);
      expect(c.read(playbackProvider).currentTrack?.id, 'second');
      windows.trayActions.add(TrayAction.toggleMini);
      await Future<void>.delayed(Duration.zero);
      expect(c.read(windowProvider).isDesktopMiniMode, true);
      windows.trayActions.add(TrayAction.restore);
      await Future<void>.delayed(Duration.zero);
      expect(c.read(windowProvider).isDesktopMiniMode, false);
      expect(windows.calls, containsAllInOrder(['exitMini', 'restore']));
      await n.enterDesktopMiniMode();
      windows.trayActions.add(TrayAction.quit);
      await Future<void>.delayed(Duration.zero);
      expect(windows.calls.sublist(windows.calls.length - 2), [
        'stop',
        'forceClose',
      ]);
      c.dispose();
      expect(windows.trayActions.hasListener, false);
      await windows.trayActions.close();
      await audio.dispose();
    },
  );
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
          audioPlayerServiceProvider.overrideWithValue(
            FakeAudioPlayerService(),
          ),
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
      test(
        'close exits with legacy preference=$enabled native=$native',
        () async {
          final settings = FakeSettingsRepository()
            ..windowPreferences = WindowPreferences(
              minimizeToDesktopWidgetOnClose: enabled,
            );
          final controller = FakeDesktopWindowController();
          final audio = OrderedStopAudio(controller.calls);
          final c = ProviderContainer(
            overrides: [
              audioPlayerServiceProvider.overrideWithValue(audio),
              settingsRepositoryProvider.overrideWithValue(settings),
              desktopWindowControllerProvider.overrideWithValue(controller),
            ],
          );
          addTearDown(c.dispose);
          addTearDown(controller.closeRequests.close);
          addTearDown(audio.dispose);
          final n = c.read(windowProvider.notifier);
          await Future<void>.delayed(Duration.zero);
          expect(controller.calls, contains('intercept:false'));
          await n.setBorderless(true);
          expect(
            controller.calls.where((c) => c == 'intercept:false'),
            hasLength(2),
          );
          expect(controller.calls, isNot(contains('intercept:true')));
          if (native) {
            controller.closeRequests.add(null);
            await Future<void>.delayed(Duration.zero);
          } else {
            await n.close();
          }
          expect(c.read(windowProvider).isDesktopMiniMode, false);
          expect(controller.calls, containsAllInOrder(['stop', 'forceClose']));
          expect(controller.calls, isNot(contains('enterMini')));
        },
      );
    }
  }
  test(
    'mini exits fullscreen first, restores preferences, drag and force exit',
    () async {
      final settings = FakeSettingsRepository();
      final controller = FakeDesktopWindowController();
      final c = ProviderContainer(
        overrides: [
          audioPlayerServiceProvider.overrideWithValue(
            FakeAudioPlayerService(),
          ),
          settingsRepositoryProvider.overrideWithValue(settings),
          desktopWindowControllerProvider.overrideWithValue(controller),
        ],
      );
      addTearDown(c.dispose);
      addTearDown(controller.closeRequests.close);
      final n = c.read(windowProvider.notifier);
      await n.setMinimizeToDesktopWidgetOnMinimize(true);
      await n.setBorderless(true);
      await n.setAlwaysOnTop(true);
      await n.setFullScreen(true);
      await n.minimize();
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
        audioPlayerServiceProvider.overrideWithValue(FakeAudioPlayerService()),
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
        audioPlayerServiceProvider.overrideWithValue(FakeAudioPlayerService()),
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
        audioPlayerServiceProvider.overrideWithValue(FakeAudioPlayerService()),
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
