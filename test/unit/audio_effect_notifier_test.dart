import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:ace_music_player/domain/models/audio_effect_config.dart';
import 'package:ace_music_player/presentation/providers/audio_effect_provider.dart';
import 'package:ace_music_player/presentation/providers/playback_provider.dart';

import '../support/playback_fakes.dart';

class DelayedEffects extends FakeSettingsRepository {
  final load = Completer<AudioEffectConfig>();
  @override
  Future<AudioEffectConfig> loadAudioEffectConfig() => load.future;
}

void main() {
  test(
    'loads, applies, custom adjustments, bypass, persistence and reset',
    () async {
      final settings = FakeSettingsRepository()
        ..audioEffect = AudioEffectConfig.forPreset(
          AudioEffectPreset.stereoStudio,
        );
      final audio = FakeAudioPlayerService();
      final container = ProviderContainer(
        overrides: [
          settingsRepositoryProvider.overrideWithValue(settings),
          audioPlayerServiceProvider.overrideWithValue(audio),
        ],
      );
      addTearDown(container.dispose);
      addTearDown(audio.dispose);
      container.read(audioEffectProvider);
      await Future<void>.delayed(Duration.zero);
      expect(
        audio.appliedFilterGraph,
        contains('format=format=floatp,lavfi=[equalizer='),
      );
      final notifier = container.read(audioEffectProvider.notifier);
      await notifier.applyPreset(AudioEffectPreset.concertHall);
      expect(audio.appliedFilterGraph, contains('equalizer=f=160'));
      await notifier.setStereoWidth(1.5);
      await notifier.setSpatialReverb(0.5);
      await notifier.setLoudnessNormalization(true);
      await notifier.setEqBand(4, 2);
      final state = container.read(audioEffectProvider).config;
      expect(state.preset, AudioEffectPreset.custom);
      expect(audio.appliedFilterGraph, contains('equalizer=f=14000'));
      expect(audio.replayGainHistory.last, true);
      expect(settings.audioEffect, state);
      await notifier.setEnabled(false);
      expect(audio.appliedFilterGraph, '');
      expect(audio.replayGainHistory.last, false);
      await notifier.reset();
      expect(settings.audioEffect, AudioEffectConfig.defaults);
      expect(() => notifier.setEqBand(5, 1), throwsRangeError);
    },
  );
  test(
    'late startup cannot overwrite user intent; rapid updates finish in order',
    () async {
      final settings = DelayedEffects();
      final audio = FakeAudioPlayerService();
      final c = ProviderContainer(
        overrides: [
          settingsRepositoryProvider.overrideWithValue(settings),
          audioPlayerServiceProvider.overrideWithValue(audio),
        ],
      );
      addTearDown(c.dispose);
      addTearDown(audio.dispose);
      final n = c.read(audioEffectProvider.notifier);
      await Future<void>.delayed(Duration.zero);
      final first = n.applyPreset(AudioEffectPreset.bassBoost);
      final last = n.setStereoWidth(2);
      settings.load.complete(AudioEffectConfig.defaults);
      await Future.wait([first, last]);
      expect(c.read(audioEffectProvider).config.stereoWidth, 2);
      expect(settings.audioEffect.stereoWidth, 2);
      expect(audio.appliedFilterGraph, contains('equalizer=f=10000'));
    },
  );
}
