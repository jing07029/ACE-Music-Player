import 'package:ace_music_player/domain/models/audio_signal_path.dart';

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ace_music_player/domain/models/audio_effect_config.dart';
import 'package:ace_music_player/domain/models/window_preferences.dart';
import 'package:ace_music_player/core/utils/audio_filter_builder.dart';
import 'package:ace_music_player/data/storage/settings_repository_impl.dart';

void main() {
  for (final driver in ['audiotrack', 'aaudio', 'opensles']) {
    test('$driver reports Android output and preserves DSP precedence', () {
      const format = AudioFormatSnapshot(sampleRate: 48000);
      expect(
        AudioSignalPath.evaluate(
          source: format,
          output: format,
          driver: driver,
        ).verdict,
        AudioSignalVerdict.mobileDirect,
      );
      expect(
        AudioSignalPath.evaluate(
          source: const AudioFormatSnapshot(),
          output: const AudioFormatSnapshot(),
          driver: driver,
        ).verdict,
        AudioSignalVerdict.mobileDirect,
      );
      expect(
        AudioSignalPath.evaluate(
          source: format,
          output: format,
          driver: driver,
          dspActive: true,
        ).verdict,
        AudioSignalVerdict.dspProcessed,
      );
    });
  }

  test('exclusive mode migration, equality and actual DSP bypass', () {
    expect(
      AudioEffectConfig.fromJson({'exclusiveAudioMode': true}).exclusiveMode,
      AudioExclusiveMode.always,
    );
    expect(
      AudioEffectConfig.fromJson({
        'exclusiveAudioMode': true,
        'exclusiveMode': 'invalid',
      }).exclusiveMode,
      AudioExclusiveMode.off,
    );
    expect(
      AudioEffectConfig.fromJson({'exclusiveMode': 'autoWhenSolo'})
          .exclusiveMode,
      AudioExclusiveMode.off,
    );
    for (final mode in AudioExclusiveMode.values) {
      final config = AudioEffectConfig.forPreset(AudioEffectPreset.bassBoost)
          .copyWith(exclusiveMode: mode);
      final restored = AudioEffectConfig.fromJson(config.toJson());
      expect(restored, config);
      expect(restored.hashCode, config.hashCode);
      expect(config.exclusiveAudioMode, mode != AudioExclusiveMode.off);
      expect(
        buildMpvAudioFilterGraph(config, exclusiveActive: false),
        isNotEmpty,
      );
      expect(
        computeDspHeadroomDb(config, exclusiveActive: false),
        greaterThan(0),
      );
      expect(buildMpvAudioFilterGraph(config, exclusiveActive: true), isEmpty);
      expect(computeDspHeadroomDb(config, exclusiveActive: true), 0);
    }
  });
  test('exclusive bypass and bounded gentle headroom', () {
    final config = AudioEffectConfig.forPreset(AudioEffectPreset.bassBoost);
    expect(computeDspHeadroomDb(config), closeTo(4.4, 0.001));
    expect(computeDspHeadroomDb(config.copyWith(exclusiveAudioMode: true)), 0);
    expect(
      buildMpvAudioFilterGraph(config.copyWith(exclusiveAudioMode: true)),
      '',
    );
    expect(computeDspHeadroomDb(config.copyWith(enabled: false)), 0);
    expect(
      computeDspHeadroomDb(
        AudioEffectConfig(enabled: true, eqGains: [-12, -1, 0]),
      ),
      0,
    );
    expect(
      computeDspHeadroomDb(AudioEffectConfig(enabled: true, eqGains: [12])),
      8,
    );
    expect(
      computeDspHeadroomDb(
        AudioEffectConfig(enabled: true, stereoWidth: 2.5, spatialReverb: 1),
      ),
      0,
    );
  });
  test('legacy five bands migrate and new output preferences round trip', () {
    final config = AudioEffectConfig.fromJson({
      'eqGains': [1, 2, 3, 4, 5],
    });
    expect(config.eqGains, [1, 1, 2, 2, 3, 3, 4, 4, 5, 5]);
    expect(config.audioDeviceId, 'auto');
    expect(config.exclusiveSoftwareVolume, true);
    final output = config.copyWith(
      audioDeviceId: 'wasapi/device',
      exclusiveSoftwareVolume: false,
    );
    expect(AudioEffectConfig.fromJson(output.toJson()), output);
    expect(output, isNot(config));
    expect(eqBandFrequencies, [
      31,
      62,
      125,
      250,
      500,
      1000,
      2000,
      4000,
      8000,
      16000,
    ]);
    expect(AudioEffectPreset.values.length, 9);
  });
  test('legacy software volume migrates while schema 2 preserves lock', () {
    expect(AudioEffectConfig.defaults.exclusiveSoftwareVolume, true);
    expect(
      AudioEffectConfig.fromJson({'exclusiveSoftwareVolume': false})
          .exclusiveSoftwareVolume,
      true,
    );
    final locked = AudioEffectConfig.defaults.copyWith(
      exclusiveSoftwareVolume: false,
    );
    expect(locked.toJson()['exclusiveVolumeSchema'], 2);
    expect(
      AudioEffectConfig.fromJson(locked.toJson()).exclusiveSoftwareVolume,
      false,
    );
  });
  test('signal verdict requires confirmed WASAPI, matching rates and no processing', () {
    AudioSignalPath evaluate({
      bool exclusive = true,
      bool dsp = false,
      bool replay = false,
      bool volume = false,
      int? rate = 44100,
      String driver = 'wasapi',
      int? sourceRate = 44100,
    }) => AudioSignalPath.evaluate(
      source: AudioFormatSnapshot(
        sampleRate: sourceRate,
        format: 's16',
        channels: 'stereo',
      ),
      output: AudioFormatSnapshot(sampleRate: rate),
      driver: driver,
      exclusiveActive: exclusive,
      dspActive: dsp,
      replayGainActive: replay,
      softwareVolumeActive: volume,
    );
    expect(evaluate().verdict, AudioSignalVerdict.bitPerfect);
    expect(evaluate(exclusive: false).verdict, AudioSignalVerdict.sharedMixer);
    expect(evaluate(driver: 'alsa').verdict, AudioSignalVerdict.sharedMixer);
    expect(
      evaluate(rate: 48000).verdict,
      AudioSignalVerdict.exclusiveResampled,
    );
    expect(evaluate(dsp: true).verdict, AudioSignalVerdict.dspProcessed);
    expect(
      evaluate(replay: true).verdict,
      isNot(AudioSignalVerdict.bitPerfect),
    );
    expect(
      evaluate(volume: true).verdict,
      AudioSignalVerdict.exclusiveSoftwareVolume,
    );
    expect(
      evaluate(volume: true, rate: 48000).verdict,
      AudioSignalVerdict.exclusiveResampled,
    );
    expect(evaluate(sourceRate: null).verdict, AudioSignalVerdict.idle);
    expect(evaluate(rate: null).verdict, AudioSignalVerdict.idle);
    expect(evaluate().source.displayText, '44.1 kHz / s16 / stereo');
  });
  test(
    'WASAPI shared verdict reports the matched system rate and headroom',
    () {
      AudioSignalPath evaluate(int mixRate, {bool dspActive = false}) =>
          AudioSignalPath.evaluate(
            source: const AudioFormatSnapshot(sampleRate: 44100),
            output: const AudioFormatSnapshot(sampleRate: 48000),
            driver: 'WASAPI',
            sharedMixSampleRate: mixRate,
            sharedLimiterHeadroomDb: 0.6,
            dspActive: dspActive,
          );

      final matched = evaluate(48000);
      expect(matched.verdict, AudioSignalVerdict.highPrecisionShared);
      expect(matched.sharedMixSampleRate, 48000);
      expect(matched.sharedLimiterHeadroomDb, 0.6);
      expect(matched.detail, contains('48.0 kHz · -0.6 dB'));
      expect(evaluate(96000).verdict, AudioSignalVerdict.sharedMixer);
      expect(
        evaluate(48000, dspActive: true).verdict,
        AudioSignalVerdict.dspProcessed,
      );
    },
  );
  test('defaults, clamps, immutable fixed bands and manual custom', () {
    final defaults = AudioEffectConfig.defaults;
    expect(defaults.enabled, false);
    expect(defaults.preset, AudioEffectPreset.pureDirect);
    expect(defaults.stereoWidth, 1);
    expect(defaults.spatialReverb, 0);
    expect(defaults.loudnessNormalization, false);
    expect(defaults.eqGains, List.filled(10, 0));
    final config = AudioEffectConfig(
      stereoWidth: 99,
      spatialReverb: -1,
      eqGains: [-99, 99, double.nan],
    );
    expect(config.stereoWidth, 2.5);
    expect(config.spatialReverb, 0);
    expect(config.eqGains, [-12, 12, 0, 0, 0, 0, 0, 0, 0, 0]);
    expect(() => config.eqGains[0] = 1, throwsUnsupportedError);
    expect(AudioEffectConfig(eqGains: List.filled(8, 1)).eqGains.length, 10);
    expect(AudioEffectConfig(stereoWidth: double.nan).stereoWidth, 1);
    expect(AudioEffectConfig(spatialReverb: 5).spatialReverb, 1);
    expect(AudioEffectConfig(stereoWidth: -1).stereoWidth, 0);
    expect(
      defaults.copyWith(stereoWidth: 1.2).preset,
      AudioEffectPreset.custom,
    );
  });
  test('every preset is bounded and round trips JSON and storage keys', () {
    for (final preset in AudioEffectPreset.values) {
      final config = AudioEffectConfig.forPreset(preset);
      expect(config.enabled, preset != AudioEffectPreset.pureDirect);
      expect(config.preset, preset);
      expect(config.stereoWidth, inInclusiveRange(0, 2.5));
      expect(config.spatialReverb, inInclusiveRange(0, 1));
      expect(config.eqGains, everyElement(inInclusiveRange(-12, 12)));
      final restored = AudioEffectConfig.fromJson(
        jsonDecode(jsonEncode(config.toJson())) as Map<String, dynamic>,
      );
      expect(restored, config);
      expect(restored.hashCode, config.hashCode);
      expect(AudioEffectPreset.fromStorageKey(preset.storageKey), preset);
      expect(preset.displayName, isNotEmpty);
    }
    expect(
      AudioEffectPreset.fromStorageKey('future'),
      AudioEffectPreset.pureDirect,
    );
    expect(AudioEffectConfig.fromJson({}), AudioEffectConfig.defaults);
  });
  test('filter syntax and deterministic ordering', () {
    String graph({
      double width = 1,
      List<double> eq = const [],
      double reverb = 0,
      bool loud = false,
    }) => buildMpvAudioFilterGraph(
      AudioEffectConfig(
        enabled: true,
        stereoWidth: width,
        eqGains: eq,
        spatialReverb: reverb,
        loudnessNormalization: loud,
      ),
    );
    expect(buildMpvAudioFilterGraph(AudioEffectConfig(stereoWidth: 2)), '');
    expect(graph(), '');
    expect(graph(width: 1.01, eq: [0.09], reverb: 0.01), '');
    expect(graph(loud: true), '');
    expect(
      graph(eq: [2, 0, -1]),
      'format=format=doublep,lavfi=[equalizer=f=31:t=o:w=1.0:g=2.0,equalizer=f=125:t=o:w=1.0:g=-1.0]',
    );
    expect(graph(width: 0), '');
    for (final preset in AudioEffectPreset.values) {
      final result = buildMpvAudioFilterGraph(
        AudioEffectConfig.forPreset(preset),
      );
      expect(result, isNot(contains('extrastereo')));
      expect(result, isNot(contains('aecho')));
      expect(result, isNot(contains('dynaudnorm')));
      expect(result, isNot(contains('aresample')));
      if (result.isNotEmpty) {
        expect(result, startsWith('format=format=doublep'));
        expect(result, contains('lavfi=[equalizer='));
      }
    }
    expect(graph(width: 1.25), '');
    expect(graph(reverb: 0.5), '');
    final extreme = graph(width: 2.5, eq: [12, -12, 12, -12, 12], reverb: 1);
    for (final gain in RegExp(r'g=(-?[0-9.]+)').allMatches(extreme)) {
      expect(double.parse(gain[1]!), inInclusiveRange(-12, 12));
    }
  });
  test(
    'window values and settings persistence, corrupt data fallback',
    () async {
      const prefs = WindowPreferences(
        borderless: true,
        fullScreen: true,
        alwaysOnTop: true,
        minimizeToDesktopWidgetOnClose: true,
      );
      expect(WindowPreferences.fromJson(prefs.toJson()), prefs);
      expect(
        WindowPreferences.fromJson(prefs.toJson()).hashCode,
        prefs.hashCode,
      );
      expect(prefs.copyWith(fullScreen: false).fullScreen, false);
      expect(WindowPreferences.defaults.minimizeToDesktopWidgetOnClose, false);
      expect(
        WindowPreferences.fromJson({'borderless': true})
            .minimizeToDesktopWidgetOnClose,
        false,
      );
      expect(
        prefs.copyWith(minimizeToDesktopWidgetOnClose: false),
        isNot(prefs),
      );
      expect(prefs.copyWith().hashCode, prefs.hashCode);
      expect(WindowPreferences.fromJson({}), WindowPreferences.defaults);
      SharedPreferences.setMockInitialValues({});
      final repo = SettingsRepositoryImpl();
      final config = AudioEffectConfig.forPreset(AudioEffectPreset.acgBright);
      await repo.saveAudioEffectConfig(config);
      await repo.saveWindowPreferences(prefs);
      expect(await repo.loadAudioEffectConfig(), config);
      expect(await repo.loadWindowPreferences(), prefs);
      final storage = await SharedPreferences.getInstance();
      await storage.setString('audio.effects', '{broken');
      await storage.setString('window.preferences', '[]');
      expect(await repo.loadAudioEffectConfig(), AudioEffectConfig.defaults);
      expect(await repo.loadWindowPreferences(), WindowPreferences.defaults);
    },
  );
}
