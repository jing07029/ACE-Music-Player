import 'package:ace_music_player/domain/models/audio_effect_config.dart';
import 'package:ace_music_player/presentation/providers/audio_effect_provider.dart';
import 'package:ace_music_player/presentation/widgets/playback_bar.dart';
import 'package:ace_music_player/presentation/widgets/precision_bar.dart';
import 'package:ace_music_player/presentation/widgets/volume_control.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'pure_listening_page_test.dart' show mountStage;

void main() {
  testWidgets('playback volume is visible, scrollable and lockable', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(920, 620);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    const sessions = MethodChannel('ace_music_player/audio_sessions');
    final messenger = tester.binding.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      sessions,
      (_) async => {'available': false},
    );
    addTearDown(() => messenger.setMockMethodCallHandler(sessions, null));
    final (container, audio, _) = await mountStage(tester, shell: true);
    final bar = find.byType(PlaybackBar);
    final slider = find.byKey(const ValueKey('playback-volume'));
    Finder inBar(String text) =>
        find.descendant(of: bar, matching: find.text(text));
    void scrollUp() => tester.binding.handlePointerEvent(
      PointerScrollEvent(
        position: tester.getCenter(slider),
        scrollDelta: const Offset(0, -100),
      ),
    );

    expect(inBar('80%'), findsOneWidget);
    scrollUp();
    await tester.pumpAndSettle();
    expect(inBar('84%'), findsOneWidget);
    expect(audio.volume, closeTo(0.84, 0.001));

    tester.view.physicalSize = const Size(390, 844);
    await tester.pumpAndSettle();
    expect(slider, findsOneWidget);
    expect(tester.takeException(), isNull);

    final effects = container.read(audioEffectProvider.notifier);
    await effects.setExclusiveSoftwareVolume(false);
    await effects.setExclusiveMode(AudioExclusiveMode.always);
    await tester.pumpAndSettle();
    expect(inBar('LOCK 100%'), findsOneWidget);
    expect(tester.takeException(), isNull);
    expect(tester.widget<PrecisionBar>(slider).onChanged, isNull);
    expect(find.byTooltip(volumeLockTooltip), findsOneWidget);
    scrollUp();
    await tester.pumpAndSettle();
    expect(audio.volume, closeTo(0.84, 0.001));
    await tester.tap(find.byTooltip('静音'));
    await tester.pumpAndSettle();
    expect(audio.volume, 0);
    await tester.pumpWidget(const SizedBox());
  });
}
