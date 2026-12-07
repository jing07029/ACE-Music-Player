import 'package:ace_music_player/presentation/widgets/desktop_title_bar.dart';
import 'package:ace_music_player/presentation/widgets/playback_bar.dart';
import 'package:ace_music_player/presentation/pages/pure_listening_page.dart';
import 'package:ace_music_player/presentation/pages/settings_page.dart';
import 'package:ace_music_player/presentation/providers/playback_provider.dart';
import 'package:ace_music_player/presentation/providers/window_provider.dart';
import 'package:ace_music_player/presentation/widgets/audio_spectrum_bars.dart';
import 'package:ace_music_player/presentation/widgets/desktop_mini_widget.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../unit/track_model_test.dart' show sampleTrack;
import 'pure_listening_page_test.dart' show mountStage;

void main() {
  testWidgets('title bar and playback dock enter mini with one click', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1180, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final (container, _, _) = await mountStage(tester, shell: true);
    await tester.tap(
      find.descendant(
        of: find.byType(PlaybackBar),
        matching: find.byTooltip('切换桌面悬浮窗'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(DesktopMiniWidget), findsOneWidget);
    await container.read(windowProvider.notifier).exitDesktopMiniMode();
    await container.read(windowProvider.notifier).setBorderless(true);
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(DesktopTitleBar),
        matching: find.byTooltip('切换桌面悬浮窗'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(DesktopMiniWidget), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
  testWidgets('380x86 mini supports transport, seek, drag, restore and quit', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1180, 740);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final (container, audio, windows) = await mountStage(tester, shell: true);
    await tester.tap(find.text('音效与设置'));
    await tester.pumpAndSettle();
    final enter = find.text('立即切换桌面悬浮窗');
    await tester.scrollUntilVisible(
      enter,
      240,
      scrollable: find
          .descendant(
            of: find.byType(SettingsPage),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.ensureVisible(enter);
    await tester.pumpAndSettle();
    await tester.tap(enter);
    tester.view.physicalSize = const Size(380, 86);
    await tester.pumpAndSettle();
    expect(find.byType(DesktopMiniWidget), findsOneWidget);
    expect(tester.getSize(find.byType(DesktopMiniWidget)), const Size(380, 86));
    expect(find.text('00:00 / 02:03'), findsOneWidget);
    expect(
      tester.widget<AudioSpectrumBars>(find.byType(AudioSpectrumBars)).barCount,
      6,
    );
    expect(tester.takeException(), isNull);
    void scrollMini(double dy) {
      tester.binding.handlePointerEvent(
        PointerScrollEvent(
          position: tester.getCenter(find.byType(DesktopMiniWidget)),
          scrollDelta: Offset(0, dy),
        ),
      );
    }

    scrollMini(-100);
    await tester.pumpAndSettle();
    expect(audio.volume, closeTo(0.84, 0.001));
    expect(find.text('音量 84%'), findsOneWidget);
    tester.view.physicalSize = const Size(300, 76);
    await tester.pumpAndSettle();
    scrollMini(100);
    await tester.pumpAndSettle();
    expect(audio.volume, closeTo(0.8, 0.001));
    expect(find.text('音量 80%'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 1200));
    await tester.pump(const Duration(milliseconds: 160));
    expect(tester.takeException(), isNull);
    tester.view.physicalSize = const Size(380, 86);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('暂停'));
    await tester.pumpAndSettle();
    expect(audio.isPlaying, false);
    await tester.tap(find.byTooltip('播放'));
    await tester.pumpAndSettle();
    expect(audio.isPlaying, true);
    final first = sampleTrack().copyWith(coverCachePath: null);
    final second = first.copyWith(id: 'second', title: '第二首');
    await container
        .read(playbackProvider.notifier)
        .playTrack(first, queue: [first, second]);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('下一首'));
    await tester.pumpAndSettle();
    expect(container.read(playbackProvider).currentTrack?.id, 'second');
    await tester.tap(find.byTooltip('上一首'));
    await tester.pumpAndSettle();
    expect(container.read(playbackProvider).currentTrack?.id, first.id);
    audio.durations.add(const Duration(seconds: 100));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('mini-progress')));
    await tester.pumpAndSettle();
    expect(audio.sought!.inSeconds, closeTo(50, 1));
    await tester.drag(
      find.byKey(const ValueKey('mini-drag')),
      const Offset(45, 0),
    );
    await tester.pumpAndSettle();
    expect(windows.calls, contains('dragMini'));
    final dragArea = find.byKey(const ValueKey('mini-drag'));
    final cover =
        tester.getTopLeft(dragArea) +
        Offset(23, tester.getSize(dragArea).height / 2);
    await tester.tapAt(cover);
    await tester.pump(const Duration(milliseconds: 60));
    await tester.tapAt(cover);
    tester.view.physicalSize = const Size(1180, 740);
    await tester.pumpAndSettle();
    expect(find.byType(DesktopMiniWidget), findsNothing);
    expect(find.byType(SettingsPage), findsOneWidget);
    await container.read(windowProvider.notifier).enterDesktopMiniMode();
    tester.view.physicalSize = const Size(380, 86);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('还原主窗口'));
    tester.view.physicalSize = const Size(1180, 740);
    await tester.pumpAndSettle();
    expect(find.byType(DesktopMiniWidget), findsNothing);
    expect(find.byType(SettingsPage), findsOneWidget);
    await container.read(windowProvider.notifier).enterDesktopMiniMode();
    tester.view.physicalSize = const Size(380, 86);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('彻底退出'));
    await tester.pumpAndSettle();
    expect(windows.calls, contains('forceClose'));
    expect(audio.isPlaying, false);
    expect(audio.stops, greaterThan(0));
    await tester.pumpWidget(const SizedBox());
  });

  for (final native in [true, false]) {
    testWidgets('settings minimize toggle enters mini native=$native', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1180, 740);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final (container, _, windows) = await mountStage(tester, shell: true);
      await tester.tap(find.text('音效与设置'));
      await tester.pumpAndSettle();
      final toggle = find.byKey(const ValueKey('desktop-mini-on-minimize'));
      expect(find.byKey(const ValueKey('desktop-mini-on-close')), findsNothing);
      expect(find.text('关闭主窗口时保留桌面悬浮窗'), findsNothing);
      await tester.scrollUntilVisible(
        toggle,
        240,
        scrollable: find
            .descendant(
              of: find.byType(SettingsPage),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.ensureVisible(toggle);
      await tester.pumpAndSettle();
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(
        container
            .read(windowProvider)
            .preferences
            .minimizeToDesktopWidgetOnMinimize,
        true,
      );
      if (native) {
        windows.minimizeRequests.add(null);
      } else {
        await container.read(windowProvider.notifier).minimize();
      }
      await tester.pumpAndSettle();
      expect(find.byType(DesktopMiniWidget), findsOneWidget);
      expect(windows.calls, contains('enterMini'));
      await tester.pumpWidget(const SizedBox());
    });
  }
  testWidgets('minimizing pure stage pops route and reveals mini', (
    tester,
  ) async {
    final (container, _, windows) = await mountStage(tester, shell: true);
    await container
        .read(windowProvider.notifier)
        .setMinimizeToDesktopWidgetOnMinimize(true);
    await tester.tap(find.byKey(const ValueKey('playback-track-info')));
    await tester.pumpAndSettle();
    expect(find.byType(PureListeningPage), findsOneWidget);
    windows.minimizeRequests.add(null);
    await tester.pumpAndSettle();
    expect(find.byType(PureListeningPage), findsNothing);
    expect(find.byType(DesktopMiniWidget), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
