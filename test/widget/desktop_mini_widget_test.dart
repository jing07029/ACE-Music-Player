import 'package:ace_music_player/core/platform/platform_service.dart';
import 'package:ace_music_player/presentation/widgets/desktop_title_bar.dart';
import 'package:ace_music_player/presentation/widgets/playback_bar.dart';
import 'package:ace_music_player/presentation/pages/pure_listening_page.dart';
import 'package:ace_music_player/presentation/pages/settings_page.dart';
import 'package:ace_music_player/presentation/providers/playback_provider.dart';
import 'package:ace_music_player/presentation/providers/window_provider.dart';
import 'package:ace_music_player/presentation/widgets/desktop_mini_widget.dart';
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
  testWidgets(
    'settings close enters 350x88 mini; transport, seek, drag, restore and quit',
    (tester) async {
      tester.view.physicalSize = const Size(1180, 740);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final (container, audio, windows) = await mountStage(tester, shell: true);
      await tester.tap(find.text('音效与设置'));
      await tester.pumpAndSettle();
      final toggle = find.byKey(const ValueKey('desktop-mini-on-close'));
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
            .minimizeToDesktopWidgetOnClose,
        true,
      );
      windows.closeRequests.add(null);
      await tester.pumpAndSettle();
      tester.view.physicalSize = const Size(350, 88);
      await tester.pumpAndSettle();
      expect(find.byType(DesktopMiniWidget), findsOneWidget);
      expect(tester.takeException(), isNull);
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
        const Offset(15, 0),
      );
      await tester.pumpAndSettle();
      expect(windows.calls, contains('dragMini'));
      windows.trayActions.add(TrayAction.restore);
      tester.view.physicalSize = const Size(1180, 740);
      await tester.pumpAndSettle();
      expect(find.byType(DesktopMiniWidget), findsNothing);
      expect(find.byType(SettingsPage), findsOneWidget);
      await container.read(windowProvider.notifier).enterDesktopMiniMode();
      await tester.pumpAndSettle();
      windows.trayActions.add(TrayAction.quit);
      await tester.pumpAndSettle();
      expect(windows.calls, contains('forceClose'));
      expect(audio.isPlaying, false);
      expect(audio.stops, greaterThan(0));
      await tester.pumpWidget(const SizedBox());
    },
  );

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
  testWidgets('closing pure stage pops route and reveals mini', (tester) async {
    final (container, _, windows) = await mountStage(tester, shell: true);
    await container
        .read(windowProvider.notifier)
        .setMinimizeToDesktopWidgetOnClose(true);
    await tester.tap(find.byKey(const ValueKey('playback-track-info')));
    await tester.pumpAndSettle();
    expect(find.byType(PureListeningPage), findsOneWidget);
    windows.closeRequests.add(null);
    await tester.pumpAndSettle();
    expect(find.byType(PureListeningPage), findsNothing);
    expect(find.byType(DesktopMiniWidget), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });
}
