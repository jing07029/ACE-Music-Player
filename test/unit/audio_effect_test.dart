import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:ace_music_player/domain/models/audio_effect_config.dart';
import 'package:ace_music_player/domain/models/window_preferences.dart';
import 'package:ace_music_player/core/utils/audio_filter_builder.dart';
import 'package:ace_music_player/data/storage/settings_repository_impl.dart';

void main() {
  test(
    'exclusive mode backward compatibility and exact effective gain headroom',
    () {
      expect(AudioEffectConfig.fromJson({}).exclusiveAudioMode, false);
      final config = AudioEffectConfig.forPreset(
        AudioEffectPreset.bassBoost,
        exclusiveAudioMode: true,
      );
      expect(AudioEffectConfig.fromJson(config.toJson()), config);
      expect(config.copyWith().exclusiveAudioMode, true);
      expect(config.copyWith(exclusiveAudioMode: false), isNot(config));
      expect(computeDspHeadroomDb(config), closeTo(4.525, 0.001));
      expect(computeDspHeadroomDb(config.copyWith(enabled: false)), 0);
      expect(
        computeDspHeadroomDb(
          AudioEffectConfig(enabled: true, eqGains: [-12, -1, 0, -2, -3]),
        ),
        0,
      );
      expect(
        computeDspHeadroomDb(AudioEffectConfig(enabled: true, eqGains: [0.09])),
        0,
      );
      expect(
        computeDspHeadroomDb(
          AudioEffectConfig.forPreset(AudioEffectPreset.acgBright),
        ),
        inExclusiveRange(1, 14),
      );
      expect(
        computeDspHeadroomDb(
          AudioEffectConfig(enabled: true, eqGains: [12, 12, 12, 12, 12]),
        ),
        14,
      );
      expect(
        computeDspHeadroomDb(
          AudioEffectConfig(enabled: true, stereoWidth: 2.5),
        ),
        closeTo(3.22, 0.001),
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
    expect(defaults.eqGains, [0, 0, 0, 0, 0]);
    final config = AudioEffectConfig(
      stereoWidth: 99,
      spatialReverb: -1,
      eqGains: [-99, 99, double.nan],
    );
    expect(config.stereoWidth, 2.5);
    expect(config.spatialReverb, 0);
    expect(config.eqGains, [-12, 12, 0, 0, 0]);
    expect(() => config.eqGains[0] = 1, throwsUnsupportedError);
    expect(AudioEffectConfig(eqGains: List.filled(8, 1)).eqGains.length, 5);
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
      'format=format=doublep,lavfi=[equalizer=f=60:t=q:w=1.41:g=2.0,equalizer=f=910:t=q:w=1.41:g=-1.0]',
    );
    expect(
      graph(width: 0),
      startsWith('format=format=doublep:channels=mono,lavfi=[equalizer='),
    );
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
    expect(graph(width: 1.25), contains('equalizer=f=10000'));
    expect(graph(reverb: 0.5), contains('equalizer=f=160'));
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
