import 'dart:io';

import 'package:ace_music_player/domain/models/audio_effect_config.dart';
import 'package:ace_music_player/domain/models/audio_signal_path.dart';
import 'package:ace_music_player/presentation/providers/audio_effect_provider.dart';

import 'pure_listening_page_test.dart' show mountStage;

import 'package:ace_music_player/presentation/pages/settings_page.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ace_music_player/app.dart';
import 'package:ace_music_player/domain/models/library_index.dart';
import 'package:ace_music_player/presentation/providers/library_provider.dart';
import 'package:ace_music_player/presentation/providers/playback_provider.dart';
import 'package:ace_music_player/presentation/providers/window_provider.dart';
import 'package:ace_music_player/presentation/providers/wallpaper_provider.dart';
import 'package:ace_music_player/presentation/widgets/desktop_title_bar.dart';

import '../support/playback_fakes.dart';
import '../unit/track_model_test.dart' show sampleTrack;
import 'app_smoke_test.dart' show MemoryLibraryRepository;

void main() {
  testWidgets(
    'ten ISO bands, live signal path, devices and exclusive bypass UI',
    (tester) async {
      tester.view.physicalSize = const Size(1180, 740);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      const sessionChannel = MethodChannel('ace_music_player/audio_sessions');
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        sessionChannel,
        (_) async => {
          'audiblePids': <int>[],
          'activeUnmutedPids': <int>[],
          'activeAppNames': <String>[],
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          sessionChannel,
          null,
        ),
      );
      final (container, audio, _) = await mountStage(tester, shell: true);
      await tester.tap(find.text('音效与设置'));
      await tester.pumpAndSettle();
      if (Platform.isWindows) {
        expect(find.textContaining('系统媒体控制（SMTC）'), findsOneWidget);
      }
      for (var i = 0; i < 10; i++) {
        expect(find.byKey(ValueKey('eq-$i')), findsOneWidget);
        expect(
          tester.widget<Slider>(find.byKey(ValueKey('eq-$i'))).onChanged,
          isNotNull,
        );
      }
      expect(find.byKey(const ValueKey('stereo-width')), findsNothing);
      expect(find.byKey(const ValueKey('spatial-reverb')), findsNothing);
      expect(find.byKey(const ValueKey('hifi-signal-path')), findsOneWidget);
      expect(find.text('待机'), findsOneWidget);
      audio.devices.add(const [
        AudioOutputDevice.auto,
        AudioOutputDevice(name: 'wasapi/dac', description: 'USB DAC'),
      ]);
      audio.signalPaths.add(
        AudioSignalPath.evaluate(
          source: const AudioFormatSnapshot(sampleRate: 44100),
          output: const AudioFormatSnapshot(sampleRate: 44100),
          driver: 'wasapi',
          exclusiveActive: true,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Bit-Perfect 原生逐位无损'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('audio-output-device')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('USB DAC').last);
      await tester.pumpAndSettle();
      expect(
        container.read(audioEffectProvider).config.audioDeviceId,
        'wasapi/dac',
      );
      audio.devices.add(const [AudioOutputDevice.auto]);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(
        tester
            .widget<DropdownButton<String>>(
              find.byKey(const ValueKey('audio-output-device')),
            )
            .value,
        'auto',
      );
      await tester.ensureVisible(
        find.byKey(const ValueKey('audio-exclusive-always')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('audio-exclusive-always')));
      await tester.pumpAndSettle();
      expect(
        container.read(audioEffectProvider).config.exclusiveAudioMode,
        true,
      );
      expect(find.textContaining('全部均衡器与音效处理已自动旁路'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('audio-exclusive-softvol')),
        findsOneWidget,
      );
      for (var i = 0; i < 10; i++) {
        expect(
          tester.widget<Slider>(find.byKey(ValueKey('eq-$i'))).onChanged,
          isNull,
        );
      }
      expect(
        tester
            .widget<ChoiceChip>(find.byKey(const ValueKey('lofi')))
            .onSelected,
        isNull,
      );
      await tester.ensureVisible(
        find.byKey(const ValueKey('audio-exclusive-auto')),
      );
      await tester.tap(find.byKey(const ValueKey('audio-exclusive-auto')));
      await tester.pump();
      expect(
        container.read(audioEffectProvider).config.exclusiveMode,
        AudioExclusiveMode.autoWhenSolo,
      );
      expect(
        tester
            .widget<SwitchListTile>(
              find.byKey(const ValueKey('audio-exclusive-softvol')),
            )
            .value,
        true,
      );
      await tester.pump(const Duration(milliseconds: 900));
      await tester.pump(const Duration(milliseconds: 900));
      await tester.pump(const Duration(milliseconds: 900));
      await tester.ensureVisible(
        find.byKey(const ValueKey('hifi-signal-path')),
      );
      await tester.pump();
      expect(
        find.byKey(const ValueKey('smart-exclusive-hint')),
        findsOneWidget,
      );
      expect(
        container.read(audioEffectProvider).smartExclusiveHint,
        contains('已激活'),
      );
      await tester.ensureVisible(
        find.byKey(const ValueKey('audio-exclusive-off')),
      );
      await tester.tap(find.byKey(const ValueKey('audio-exclusive-off')));
      await tester.pumpAndSettle();
      expect(
        container.read(audioEffectProvider).config.exclusiveMode,
        AudioExclusiveMode.off,
      );
      await tester.pumpWidget(const SizedBox());
    },
  );
  for (final size in [
    const Size(1180, 740),
    const Size(920, 620),
    const Size(390, 844),
  ]) {
    testWidgets('settings and desktop shortcuts at $size', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final audio = FakeAudioPlayerService();
      final settings = FakeSettingsRepository();
      final controller = FakeDesktopWindowController();
      addTearDown(audio.dispose);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            audioPlayerServiceProvider.overrideWithValue(audio),
            settingsRepositoryProvider.overrideWithValue(settings),
            desktopWindowControllerProvider.overrideWithValue(controller),
            wallpaperServiceProvider.overrideWithValue(FakeWallpaperService()),
            libraryRepositoryProvider.overrideWithValue(
              MemoryLibraryRepository(
                LibraryIndex(
                  tracks: [sampleTrack().copyWith(coverCachePath: null)],
                ),
              ),
            ),
          ],
          child: const AceMusicPlayerApp(),
        ),
      );
      await tester.pumpAndSettle();
      // Search input retains typing and arrow keys without invoking shortcuts.
      final sheet = tester
          .state<ScaffoldState>(find.byType(Scaffold))
          .showBottomSheet(
            (context) =>
                const Padding(padding: EdgeInsets.all(8), child: TextField()),
          );
      await tester.pumpAndSettle();
      final search = find.byType(TextField);
      await tester.tap(search.first);
      await tester.pumpAndSettle();
      await tester.enterText(search.first, 'm ');
      await tester.sendKeyEvent(LogicalKeyboardKey.keyM);
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.sendKeyEvent(LogicalKeyboardKey.f11);
      await tester.pumpAndSettle();
      expect(audio.isPlaying, false);
      expect(audio.volume, 0.8);
      expect(controller.preferences.fullScreen, false);
      sheet.close();
      await tester.pumpAndSettle();
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pumpAndSettle();
      expect(audio.isPlaying, true);
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pumpAndSettle();
      expect(audio.isPlaying, false);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyM);
      await tester.pumpAndSettle();
      expect(audio.volume, 0);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyM);
      await tester.pumpAndSettle();
      expect(audio.volume, 0.8);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pumpAndSettle();
      expect(audio.sought, const Duration(seconds: 5));
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pumpAndSettle();
      expect(audio.sought, Duration.zero);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.pumpAndSettle();
      expect(audio.volume, closeTo(0.85, 0.001));
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowDown);
      await tester.pumpAndSettle();
      expect(audio.volume, closeTo(0.8, 0.001));
      await tester.tap(find.text(size.width < 900 ? '设置' : '音效与设置').last);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(find.byKey(const ValueKey('stereoStudio')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('stereoStudio')));
      await tester.pumpAndSettle();
      expect(
        audio.appliedFilterGraph,
        contains('format=format=doublep,lavfi=[equalizer='),
      );
      final borderless = find.text('无边框模式');
      final scrollable = find.descendant(
        of: find.byType(SettingsPage),
        matching: find.byType(Scrollable),
      );
      await tester.scrollUntilVisible(borderless, 300, scrollable: scrollable);
      await tester.pumpAndSettle();
      await tester.tap(borderless);
      await tester.pumpAndSettle();
      expect(settings.windowPreferences.borderless, true);
      expect(
        find.descendant(
          of: find.byType(DesktopTitleBar),
          matching: find.textContaining('ACE // LOSSLESS'),
        ),
        findsOneWidget,
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.f11);
      await tester.pumpAndSettle();
      expect(controller.preferences.fullScreen, true);
      // Fullscreen hides window controls and retains PlaybackBar.
      expect(
        find.descendant(
          of: find.byType(DesktopTitleBar),
          matching: find.textContaining('ACE // LOSSLESS'),
        ),
        findsNothing,
      );
      expect(find.byKey(const ValueKey('playback-track-info')), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(controller.preferences.fullScreen, false);
      expect(controller.preferences.borderless, true);
      expect(find.byKey(const ValueKey('playback-track-info')), findsOneWidget);
      final last = find.text('桌面快捷键');
      await tester.scrollUntilVisible(last, 200, scrollable: scrollable);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  }
}
