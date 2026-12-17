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

class ExclusiveFailureAudio extends FakeAudioPlayerService {
  final enable = Completer<void>();

  @override
  Future<void> setExclusiveAudio(
    bool value, {
    bool allowSoftwareVolume = true,
    double systemCompensationDb = 0,
    bool systemMuted = false,
    int? sharedMixSampleRate,
  }) async {
    if (value) await enable.future;
    await super.setExclusiveAudio(
      value,
      allowSoftwareVolume: allowSoftwareVolume,
      systemCompensationDb: systemCompensationDb,
      systemMuted: systemMuted,
      sharedMixSampleRate: sharedMixSampleRate,
    );
  }
}

void main() {
  testWidgets('failed exclusive activation restores shared volume and EQ', (
    tester,
  ) async {
    final audio = ExclusiveFailureAudio();
    final settings = FakeSettingsRepository();
    final c = ProviderContainer.test(
      overrides: [
        audioPlayerServiceProvider.overrideWithValue(audio),
        audioSessionMonitorProvider.overrideWithValue(
          FakeAudioSessionMonitor(),
        ),
        settingsRepositoryProvider.overrideWithValue(settings),
        windowsAudioOutputProvider.overrideWithValue(true),
      ],
    );
    addTearDown(audio.dispose);
    final notifier = c.read(audioEffectProvider.notifier);
    await notifier.applyPreset(AudioEffectPreset.bassBoost);
    await notifier.setExclusiveSoftwareVolume(false);
    final activation = notifier.setExclusiveMode(AudioExclusiveMode.always);
    await tester.pump();
    expect(c.read(audioEffectProvider).isVolumeLocked, false);
    audio.enable.completeError(StateError('device busy'));
    await activation;
    final state = c.read(audioEffectProvider);
    expect(state.effectiveExclusiveActive, false);
    expect(state.isVolumeLocked, false);
    expect(state.config.exclusiveMode, AudioExclusiveMode.off);
    expect(state.errorMessage, contains('已回退共享模式'));
    expect(settings.audioEffect, state.config);
    await notifier.setEqBand(0, 4);
    expect(audio.appliedFilterGraph, contains('g=4'));
  });

  testWidgets(
    'device changes debounce endpoint refresh and preserve the selected device',
    (tester) async {
      final audio = FakeAudioPlayerService();
      final settings = FakeSettingsRepository();
      final monitor = FakeAudioSessionMonitor();
      final c = ProviderContainer.test(
        overrides: [
          audioPlayerServiceProvider.overrideWithValue(audio),
          audioSessionMonitorProvider.overrideWithValue(monitor),
          settingsRepositoryProvider.overrideWithValue(settings),
          windowsAudioOutputProvider.overrideWithValue(true),
        ],
      );
      addTearDown(audio.dispose);
      final notifier = c.read(audioEffectProvider.notifier);
      const dac = AudioOutputDevice(name: 'wasapi/dac', description: 'DAC');
      const speakers = AudioOutputDevice(
        name: 'wasapi/speakers',
        description: 'Speakers',
      );
      audio.devices.add(const [AudioOutputDevice.auto, dac]);
      await tester.pump(const Duration(milliseconds: 150));
      await notifier.setAudioDevice(dac.name);
      await notifier.setExclusiveMode(AudioExclusiveMode.always);
      monitor.endpointQueries.clear();
      monitor.endpoint = const EndpointVolumeSnapshot(
        available: true,
        levelDb: -9,
        muted: true,
        mixSampleRate: 96000,
      );
      audio.devices.add(const [AudioOutputDevice.auto, dac, speakers]);
      audio.devices.add(const [AudioOutputDevice.auto, speakers]);
      await tester.pump(const Duration(milliseconds: 150));
      expect(monitor.endpointQueries, ['auto']);
      expect(audio.deviceHistory.last, 'auto');
      expect(audio.exclusiveCompensationHistory.last, (db: 0.0, muted: true));
      monitor.endpoint = const EndpointVolumeSnapshot(
        available: true,
        levelDb: -9,
        mixSampleRate: 96000,
      );
      audio.devices.add(const [AudioOutputDevice.auto]);
      await tester.pump(const Duration(milliseconds: 150));
      expect(audio.exclusiveCompensationHistory.last, (db: 9.0, muted: false));
      expect(settings.audioEffect.audioDeviceId, dac.name);
      monitor.endpointQueries.clear();
      audio.devices.add(const [AudioOutputDevice.auto]);
      await tester.pump(const Duration(milliseconds: 150));
      expect(monitor.endpointQueries, isEmpty);

      await notifier.setExclusiveMode(AudioExclusiveMode.off);
      monitor.endpointQueries.clear();
      monitor.endpoint = const EndpointVolumeSnapshot(mixSampleRate: 48000);
      audio.devices.add(const [AudioOutputDevice.auto, speakers, dac]);
      await tester.pump(const Duration(milliseconds: 150));
      expect(monitor.endpointQueries, [dac.name]);
      expect(audio.deviceHistory.last, dac.name);
      expect(audio.sharedOutputTargets.last.mixRate, 48000);
    },
  );

  testWidgets(
    'Windows queries MixFormat, switches exclusive manually and leaves no polling',
    (tester) async {
      final audio = FakeAudioPlayerService();
      final monitor = FakeAudioSessionMonitor()
        ..endpoint = const EndpointVolumeSnapshot(mixSampleRate: 48000);
      final container = ProviderContainer(
        overrides: [
          audioPlayerServiceProvider.overrideWithValue(audio),
          audioSessionMonitorProvider.overrideWithValue(monitor),
          windowsAudioOutputProvider.overrideWithValue(true),
          settingsRepositoryProvider.overrideWithValue(
            FakeSettingsRepository(),
          ),
        ],
      );
      final notifier = container.read(audioEffectProvider.notifier);
      await tester.pump();
      expect(monitor.endpointQueries, ['auto']);
      expect(audio.sharedOutputTargets.single, (
        mixRate: 48000,
        headroomDb: 0.6,
      ));

      monitor.endpoint = const EndpointVolumeSnapshot(
        available: true,
        levelDb: -18,
        mixSampleRate: 96000,
      );
      await notifier.setAudioDevice('wasapi/dac');
      expect(monitor.endpointQueries, ['auto', 'wasapi/dac']);
      expect(audio.deviceHistory.last, 'wasapi/dac');
      expect(audio.sharedOutputTargets.last, (mixRate: 96000, headroomDb: 0.6));
      await notifier.applyPreset(AudioEffectPreset.bassBoost);
      expect(audio.appliedFilterGraph, isNotEmpty);
      await notifier.setExclusiveMode(AudioExclusiveMode.always);
      expect(
        container.read(audioEffectProvider).effectiveExclusiveActive,
        true,
      );
      expect(audio.appliedFilterGraph, isEmpty);
      expect(audio.exclusiveCompensationHistory.last, (db: 18.0, muted: false));
      await notifier.setExclusiveSoftwareVolume(false);
      expect(container.read(audioEffectProvider).isVolumeLocked, true);

      final queries = monitor.endpointQueries.length;
      audio.playing.add(false);
      await tester.pump(const Duration(seconds: 10));
      expect(monitor.endpointQueries, hasLength(queries));
      expect(
        container.read(audioEffectProvider).effectiveExclusiveActive,
        true,
      );

      monitor.endpoint = const EndpointVolumeSnapshot(mixSampleRate: 7000);
      await notifier.setExclusiveMode(AudioExclusiveMode.off);
      expect(
        container.read(audioEffectProvider).effectiveExclusiveActive,
        false,
      );
      expect(audio.sharedOutputTargets.last, (mixRate: null, headroomDb: 0.6));
      expect(audio.appliedFilterGraph, isNotEmpty);
      expect(audio.headroomHistory.last, greaterThan(0));
      container.dispose();
      await audio.dispose();
    },
  );
  test(
    'non-Windows playback preserves DSP and skips Windows endpoint calls',
    () async {
      final audio = FakeAudioPlayerService();
      final monitor = FakeAudioSessionMonitor();
      final container = ProviderContainer(
        overrides: [
          audioPlayerServiceProvider.overrideWithValue(audio),
          audioSessionMonitorProvider.overrideWithValue(monitor),
          windowsAudioOutputProvider.overrideWithValue(false),
          settingsRepositoryProvider.overrideWithValue(
            FakeSettingsRepository(),
          ),
        ],
      );
      addTearDown(audio.dispose);
      addTearDown(container.dispose);
      final notifier = container.read(audioEffectProvider.notifier);
      await notifier.applyPreset(AudioEffectPreset.bassBoost);
      await notifier.setExclusiveMode(AudioExclusiveMode.always);
      expect(
        container.read(audioEffectProvider).effectiveExclusiveActive,
        false,
      );
      expect(monitor.endpointQueries, isEmpty);
      expect(audio.sharedOutputTargets, isEmpty);
      expect(audio.exclusiveHistory, isEmpty);
      expect(audio.appliedFilterGraph, isNotEmpty);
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
          windowsAudioOutputProvider.overrideWithValue(true),
          audioSessionMonitorProvider.overrideWithValue(
            FakeAudioSessionMonitor(),
          ),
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
