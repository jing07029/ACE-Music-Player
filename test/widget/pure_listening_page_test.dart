import 'dart:ui' show PointerDeviceKind;

import 'package:ace_music_player/app.dart';
import 'package:ace_music_player/domain/models/library_index.dart';
import 'package:ace_music_player/domain/models/pure_stage_config.dart';
import 'package:ace_music_player/domain/models/wallpaper_config.dart';
import 'package:ace_music_player/presentation/pages/pure_listening_page.dart';
import 'package:ace_music_player/presentation/providers/library_provider.dart';
import 'package:ace_music_player/presentation/providers/lyric_provider.dart';
import 'package:ace_music_player/presentation/providers/playback_provider.dart';
import 'package:ace_music_player/presentation/providers/pure_stage_provider.dart';
import 'package:ace_music_player/presentation/providers/wallpaper_provider.dart';
import 'package:ace_music_player/presentation/providers/window_provider.dart';
import 'package:ace_music_player/presentation/widgets/audio_spectrum_bars.dart';
import 'package:ace_music_player/presentation/widgets/precision_bar.dart';
import 'package:ace_music_player/presentation/widgets/wallpaper_backdrop.dart';
import 'package:ace_music_player/presentation/widgets/synced_lyrics_view.dart';
import 'package:flutter/gestures.dart' show PointerScrollEvent;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../support/playback_fakes.dart';
import '../unit/track_model_test.dart' show sampleTrack;
import '../unit/lyric_notifier_test.dart' show bilingualDocument;
import 'app_smoke_test.dart' show MemoryLibraryRepository;

Future<(ProviderContainer, FakeAudioPlayerService, FakeDesktopWindowController)>
mountStage(
  WidgetTester tester, {
  PureStageStyle style = PureStageStyle.zen,
  bool shell = false,
  bool autoHide = true,
  bool desktop = true,
  bool withLyrics = true,
}) async {
  final audio = FakeAudioPlayerService();
  final windows = FakeDesktopWindowController(isDesktop: desktop);
  final track = sampleTrack().copyWith(
    coverCachePath: null,
    customLyricPath: null,
  );
  final container = ProviderContainer(
    overrides: [
      settingsRepositoryProvider.overrideWithValue(
        FakeSettingsRepository()
          ..pureStage = PureStageConfig(style: style, autoHideHud: autoHide),
      ),
      desktopWindowControllerProvider.overrideWithValue(windows),
      audioPlayerServiceProvider.overrideWithValue(audio),
      libraryRepositoryProvider.overrideWithValue(
        MemoryLibraryRepository(LibraryIndex(tracks: [track])),
      ),
      lyricRepositoryProvider.overrideWithValue(
        FakeLyricRepository()..document = withLyrics ? bilingualDocument : null,
      ),
      wallpaperServiceProvider.overrideWithValue(FakeWallpaperService()),
    ],
  );
  addTearDown(() async {
    container.dispose();
    await audio.dispose();
  });
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: shell
          ? const AceMusicPlayerApp()
          : const MaterialApp(home: PureListeningPage()),
    ),
  );
  await tester.pumpAndSettle();
  await container.read(playbackProvider.notifier).playTrack(track);
  audio.durations.add(const Duration(seconds: 123));
  await tester.pumpAndSettle();
  return (container, audio, windows);
}

void main() {
  for (final shell in [false, true]) {
    testWidgets(
      'switching tracks cancels the active seek gesture (shell=$shell)',
      (tester) async {
        final (container, audio, _) = await mountStage(tester, shell: shell);
        final player = container.read(playbackProvider.notifier);
        await player.playQueue([sampleTrack(), sampleTrack(id: 'second')]);
        await tester.pumpAndSettle();
        final progress = find.byKey(
          ValueKey(shell ? 'playback-progress' : 'stage-progress'),
        );
        final gesture = await tester.startGesture(tester.getCenter(progress));
        await gesture.moveBy(const Offset(30, 0));
        await gesture.moveBy(const Offset(20, 0));
        await tester.pump();
        expect(audio.sought, isNull);

        await player.next();
        await tester.pump();
        await gesture.up();
        await tester.pumpAndSettle();
        expect(container.read(playbackProvider).currentTrack?.id, 'second');
        expect(audio.sought, isNull);

        await tester.tap(progress);
        await tester.pumpAndSettle();
        expect(audio.sought, isNotNull);
      },
    );
  }

  for (final info in [true, false]) {
    testWidgets(
      'shell opens stage through ${info ? 'track info' : 'button'} and returns',
      (tester) async {
        await mountStage(tester, shell: true);
        await tester.tap(
          info
              ? find.byKey(const ValueKey('playback-track-info'))
              : find.byTooltip('纯净听歌模式').last,
        );
        await tester.pumpAndSettle();
        expect(find.byType(PureListeningPage), findsOneWidget);
        expect(find.byTooltip('导入 .lrc'), findsNothing);
        expect(find.text('导入 .lrc 歌词'), findsNothing);
        expect(find.byType(ChoiceChip), findsNothing);
        expect(find.text('全部音乐'), findsNothing);
        expect(find.text('返回'), findsOneWidget);
        await tester.tap(find.text('返回'));
        await tester.pumpAndSettle();
        expect(find.byType(PureListeningPage), findsNothing);
        expect(find.text('全部音乐'), findsWidgets);
        await tester.pumpWidget(const SizedBox());
      },
    );
  }

  for (final size in [
    const Size(1180, 740),
    const Size(920, 620),
    const Size(390, 844),
  ]) {
    for (final style in PureStageStyle.values) {
      testWidgets(
        'playing stage $style at $size settles and disposes without timers',
        (tester) async {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          final (_, audio, _) = await mountStage(tester, style: style);
          audio.positions.add(const Duration(milliseconds: 4800));
          await tester.pumpAndSettle();
          expect(find.byType(AudioSpectrumBars), findsWidgets);
          expect(find.byKey(const ValueKey('stage-volume')), findsOneWidget);
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox());
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        },
      );
    }
  }
  testWidgets(
    'stage buttons and gestures control playback, fullscreen and wallpaper',
    (tester) async {
      final (container, audio, windows) = await mountStage(tester);
      await tester.tap(find.byTooltip('暂停'));
      await tester.pumpAndSettle();
      expect(audio.isPlaying, false);
      await tester.tap(find.byTooltip('播放').first);
      await tester.pumpAndSettle();
      expect(audio.isPlaying, true);
      await tester.tap(find.byKey(const ValueKey('stage-progress')));
      await tester.pumpAndSettle();
      expect(audio.sought!.inSeconds, closeTo(61.5, 1));
      await tester.tap(find.byTooltip('静音'));
      await tester.pumpAndSettle();
      expect(container.read(playbackProvider).isMuted, true);
      await tester.tap(find.byTooltip('全屏'));
      await tester.pumpAndSettle();
      expect(windows.preferences.fullScreen, true);
      // Fullscreen retains transport and hides window chrome.
      expect(find.byKey(const ValueKey('stage-bottom-hud')), findsOneWidget);
      final volumeSlider = find.byKey(const ValueKey('stage-volume'));
      expect(volumeSlider, findsOneWidget);
      tester.binding.handlePointerEvent(
        PointerScrollEvent(
          position: tester.getCenter(volumeSlider),
          scrollDelta: const Offset(0, -100),
        ),
      );
      await tester.pumpAndSettle();
      expect(audio.volume, closeTo(0.04, 0.001));
      expect(find.byTooltip('上一首'), findsOneWidget);
      expect(find.byTooltip('下一首'), findsOneWidget);
      await tester.tap(find.byTooltip(audio.isPlaying ? '暂停' : '播放'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('最小化'), findsNothing);
      expect(find.byTooltip('最大化 / 还原'), findsNothing);
      expect(find.byTooltip('关闭'), findsNothing);
      await tester.tap(find.byTooltip('退出全屏'));
      await tester.pumpAndSettle();
      expect(windows.preferences.fullScreen, false);
      expect(find.byKey(const ValueKey('stage-bottom-hud')), findsOneWidget);
      await tester.tap(find.byTooltip('清晰壁纸'));
      await tester.pumpAndSettle();
      expect(container.read(pureStageProvider).config.crispWallpaper, false);
      expect(
        tester
            .widget<WallpaperBackdrop>(find.byType(WallpaperBackdrop))
            .crispWallpaper,
        false,
      );
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'fullscreen HUD hides after 3.5 seconds, hover and touch wake, drag stays visible',
    (tester) async {
      final (container, _, _) = await mountStage(tester);
      await container.read(windowProvider.notifier).setFullScreen(true);
      await tester.pumpAndSettle();
      double opacity() => tester
          .widget<AnimatedOpacity>(find.byKey(const ValueKey('stage-top-hud')))
          .opacity;
      await tester.pump(const Duration(milliseconds: 3500));
      await tester.pumpAndSettle();
      expect(opacity(), 0);
      expect(
        tester
            .widget<AnimatedOpacity>(
              find.byKey(const ValueKey('stage-bottom-hud')),
            )
            .opacity,
        0,
      );
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: const Offset(5, 200));
      await mouse.moveTo(const Offset(50, 200));
      await tester.pumpAndSettle();
      expect(opacity(), 1);
      expect(
        tester
            .widget<AnimatedOpacity>(
              find.byKey(const ValueKey('stage-bottom-hud')),
            )
            .opacity,
        1,
      );
      final slider = find.byKey(const ValueKey('stage-progress'));
      final touch = await tester.startGesture(tester.getCenter(slider));
      await touch.moveBy(const Offset(40, 0));
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      expect(opacity(), 1);
      expect(
        tester
            .widget<AnimatedOpacity>(
              find.byKey(const ValueKey('stage-bottom-hud')),
            )
            .opacity,
        1,
      );
      await touch.up();
      await tester.pumpAndSettle();
      await tester.pump(const Duration(milliseconds: 3500));
      await tester.pumpAndSettle();
      expect(opacity(), 0);
      expect(
        tester
            .widget<AnimatedOpacity>(
              find.byKey(const ValueKey('stage-bottom-hud')),
            )
            .opacity,
        0,
      );
      await tester.tapAt(const Offset(50, 200));
      await tester.pumpAndSettle();
      expect(opacity(), 1);
      expect(
        tester
            .widget<AnimatedOpacity>(
              find.byKey(const ValueKey('stage-bottom-hud')),
            )
            .opacity,
        1,
      );
      await mouse.removePointer();
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'disabled auto hide keeps HUD visible; stream lyrics seek includes offset',
    (tester) async {
      final (_, audio, _) = await mountStage(
        tester,
        style: PureStageStyle.stream,
        autoHide: false,
      );
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<AnimatedOpacity>(
              find.byKey(const ValueKey('stage-top-hud')),
            )
            .opacity,
        1,
      );
      expect(
        tester
            .widget<SyncedLyricsView>(find.byType(SyncedLyricsView))
            .transparentMode,
        true,
      );
      final backdrop = tester.widget<WallpaperBackdrop>(
        find.byType(WallpaperBackdrop),
      );
      final progress = find.byKey(const ValueKey('stage-progress'));
      final lyricView = find.byType(SyncedLyricsView);
      audio.positions.add(const Duration(milliseconds: 1800));
      await tester.pumpAndSettle();
      final firstLine = tester.widget<SyncedLyricsView>(lyricView);
      audio.positions.add(const Duration(milliseconds: 1900));
      await tester.pumpAndSettle();
      expect(tester.widget<PrecisionBar>(progress).value, 1900);
      expect(tester.widget<SyncedLyricsView>(lyricView), same(firstLine));
      expect(
        tester.widget<WallpaperBackdrop>(find.byType(WallpaperBackdrop)),
        same(backdrop),
      );
      audio.positions.add(const Duration(milliseconds: 4800));
      await tester.pumpAndSettle();
      expect(tester.widget<SyncedLyricsView>(lyricView).activeIndex, 1);
      await tester.tap(find.byKey(const ValueKey('lyric-line-1')));
      await tester.pumpAndSettle();
      expect(audio.sought, const Duration(milliseconds: 4800));
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets(
    'empty stream is frameless and styles switch by click without lyric tools',
    (tester) async {
      final (container, _, _) = await mountStage(
        tester,
        style: PureStageStyle.stream,
        withLyrics: false,
      );
      expect(find.text('暂无歌词'), findsOneWidget);
      expect(find.text('导入 .lrc 歌词'), findsNothing);
      expect(find.text('管理歌词文件夹'), findsNothing);
      expect(find.byTooltip('导入 .lrc'), findsNothing);
      expect(find.byType(ChoiceChip), findsNothing);
      final view = tester.widget<SyncedLyricsView>(
        find.byType(SyncedLyricsView),
      );
      expect(view.onImportLyric, isNull);
      expect(view.onManageDirectories, isNull);
      for (final style in PureStageStyle.values) {
        await tester.tap(find.byKey(ValueKey('stage-style-${style.name}')));
        await tester.pumpAndSettle();
        expect(container.read(pureStageProvider).config.style, style);
      }
      await tester.pumpWidget(const SizedBox());
    },
  );
  testWidgets('crisp custom wallpaper has no blur and clear central scrim', (
    tester,
  ) async {
    final (container, _, _) = await mountStage(tester);
    await container
        .read(wallpaperProvider.notifier)
        .setMode(WallpaperMode.customImage);
    await tester.pumpAndSettle();
    expect(find.byType(ImageFiltered), findsNothing);
    final backdrop = find.byType(WallpaperBackdrop);
    final decorations = tester.widgetList<DecoratedBox>(
      find.descendant(of: backdrop, matching: find.byType(DecoratedBox)),
    );
    expect(
      decorations.any(
        (d) =>
            d.decoration is BoxDecoration &&
            ((d.decoration as BoxDecoration).gradient?.colors
                        .where((c) => c == Colors.transparent)
                        .length ??
                    0) ==
                2,
      ),
      true,
    );
    await tester.pumpWidget(const SizedBox());
  });
}
