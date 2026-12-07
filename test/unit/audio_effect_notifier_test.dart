import 'package:ace_music_player/core/utils/smart_exclusive_arbiter.dart';
import 'package:ace_music_player/core/platform/audio_session_monitor.dart';
import 'package:ace_music_player/domain/models/audio_signal_path.dart';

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
  testWidgets(
    'smart mode promotes, yields, restores DSP, pauses and stops polling',
    (tester) async {
      final audio = FakeAudioPlayerService();
      final monitor = FakeAudioSessionMonitor()
        ..endpoint = const EndpointVolumeSnapshot(
          available: true,
          levelDb: -18,
        );
      final c = ProviderContainer(
        overrides: [
          audioPlayerServiceProvider.overrideWithValue(audio),
          audioSessionMonitorProvider.overrideWithValue(monitor),
          settingsRepositoryProvider.overrideWithValue(
            FakeSettingsRepository(),
          ),
        ],
      );
      final n = c.read(audioEffectProvider.notifier);
      await tester.pump();
      await n.applyPreset(AudioEffectPreset.bassBoost);
      await n.setAudioDevice('wasapi/dac');
      await n.setExclusiveMode(AudioExclusiveMode.autoWhenSolo);
      audio.playing.add(true);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 900));
      expect(c.read(audioEffectProvider).effectiveExclusiveActive, false);
      await tester.pump(const Duration(milliseconds: 900));
      expect(c.read(audioEffectProvider).effectiveExclusiveActive, false);
      await tester.pump(const Duration(milliseconds: 900));
      expect(c.read(audioEffectProvider).effectiveExclusiveActive, true);
      expect(audio.appliedFilterGraph, isEmpty);
      expect(audio.softwareVolumeHistory.last, true);
      expect(audio.exclusiveCompensationHistory.last, (db: 18.0, muted: false));
      expect(monitor.endpointQueries, ['wasapi/dac']);
      expect(monitor.deviceId, 'wasapi/dac');
      final transitions = audio.exclusiveHistory.length;
      monitor.snapshot = const OtherAudioSessionsSnapshot(
        endpointVolume: EndpointVolumeSnapshot(available: true, levelDb: -24),
      );
      await tester.pump(const Duration(milliseconds: 900));
      expect(audio.exclusiveHistory.length, transitions);
      expect(audio.compensationUpdates.last, (db: 24.0, muted: false));
      await n.setExclusiveSoftwareVolume(false);
      expect(audio.softwareVolumeHistory.last, false);
      expect(c.read(audioEffectProvider).isVolumeLocked, true);
      final updates = audio.compensationUpdates.length;
      await tester.pump(const Duration(milliseconds: 900));
      expect(audio.compensationUpdates.length, updates);
      monitor.snapshot = const OtherAudioSessionsSnapshot(
        smtcPlayingApps: ['chrome.exe'],
      );
      await tester.pump(const Duration(milliseconds: 900));
      expect(c.read(audioEffectProvider).effectiveExclusiveActive, false);
      expect(audio.appliedFilterGraph, isNotEmpty);
      expect(audio.headroomHistory.last, greaterThan(0));
      expect(
        c.read(audioEffectProvider).smartExclusiveHint,
        contains('chrome.exe'),
      );
      monitor.snapshot = const OtherAudioSessionsSnapshot();
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 900));
        expect(c.read(audioEffectProvider).effectiveExclusiveActive, false);
      }
      await tester.pump(const Duration(milliseconds: 900));
      expect(c.read(audioEffectProvider).effectiveExclusiveActive, true);
      audio.playing.add(false);
      await tester.pump();
      expect(c.read(audioEffectProvider).effectiveExclusiveActive, false);
      expect(audio.exclusiveHistory.last, false);
      await n.setExclusiveMode(AudioExclusiveMode.off);
      final queries = monitor.queries;
      await tester.pump(const Duration(seconds: 3));
      expect(monitor.queries, queries);
      await n.setExclusiveMode(AudioExclusiveMode.autoWhenSolo);
      c.dispose();
      await tester.pump(const Duration(seconds: 3));
      expect(monitor.queries, queries);
      await audio.dispose();
    },
  );
  test(
    'live streams survive config changes and unsubscribe on disposal',
    () async {
      final audio = FakeAudioPlayerService();
      final c = ProviderContainer(
        overrides: [
          audioPlayerServiceProvider.overrideWithValue(audio),
          settingsRepositoryProvider.overrideWithValue(
            FakeSettingsRepository(),
          ),
        ],
      );
      c.read(audioEffectProvider);
      await Future<void>.delayed(Duration.zero);
      final path = AudioSignalPath.evaluate(
        source: const AudioFormatSnapshot(sampleRate: 48000),
        output: const AudioFormatSnapshot(sampleRate: 48000),
        driver: 'wasapi',
      );
      audio.signalPaths.add(path);
      audio.devices.add(const [
        AudioOutputDevice.auto,
        AudioOutputDevice(name: 'wasapi/dac', description: 'DAC'),
      ]);
      await c.read(audioEffectProvider.notifier).setEqBand(9, 4);
      expect(c.read(audioEffectProvider).signalPath, same(path));
      expect(c.read(audioEffectProvider).audioDevices.length, 2);
      c.dispose();
      expect(audio.signalPaths.hasListener, false);
      expect(audio.devices.hasListener, false);
      await audio.dispose();
    },
  );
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
        contains('format=format=doublep,lavfi=[equalizer='),
      );
      final notifier = container.read(audioEffectProvider.notifier);
      await notifier.applyPreset(AudioEffectPreset.concertHall);
      expect(audio.appliedFilterGraph, contains('equalizer=f=31'));
      await notifier.setStereoWidth(1.5);
      await notifier.setSpatialReverb(0.5);
      await notifier.setLoudnessNormalization(true);
      await notifier.setEqBand(9, 2);
      final state = container.read(audioEffectProvider).config;
      expect(state.preset, AudioEffectPreset.custom);
      expect(audio.appliedFilterGraph, contains('equalizer=f=16000'));
      expect(audio.replayGainHistory.last, true);
      expect(settings.audioEffect, state);
      await notifier.setExclusiveAudioMode(true);
      expect(audio.exclusiveHistory.last, true);
      expect(settings.audioEffect.exclusiveAudioMode, true);
      expect(audio.appliedFilterGraph, '');
      expect(audio.softwareVolumeHistory.last, true);
      await notifier.setExclusiveSoftwareVolume(false);
      expect(audio.softwareVolumeHistory.last, false);
      expect(container.read(audioEffectProvider).isVolumeLocked, true);
      await notifier.setExclusiveSoftwareVolume(true);
      expect(audio.softwareVolumeHistory.last, true);
      expect(container.read(audioEffectProvider).isVolumeLocked, false);
      await notifier.setAudioDevice('wasapi/test');
      expect(audio.deviceHistory.last, 'wasapi/test');
      expect(settings.audioEffect.audioDeviceId, 'wasapi/test');
      await notifier.applyPreset(AudioEffectPreset.bassBoost);
      expect(audio.exclusiveHistory.last, true);
      expect(settings.audioEffect.audioDeviceId, 'wasapi/test');
      await notifier.setExclusiveAudioMode(false);
      expect(audio.appliedFilterGraph, isNotEmpty);
      expect(audio.headroomHistory.last, closeTo(4.4, 0.001));
      await notifier.setEnabled(false);
      expect(audio.headroomHistory.last, 0);
      expect(audio.appliedFilterGraph, '');
      expect(audio.replayGainHistory.last, false);
      await notifier.reset();
      expect(settings.audioEffect, AudioEffectConfig.defaults);
      expect(() => notifier.setEqBand(10, 1), throwsRangeError);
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
      expect(audio.appliedFilterGraph, contains('equalizer=f=16000'));
    },
  );
}
