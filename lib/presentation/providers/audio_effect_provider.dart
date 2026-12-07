import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/audio_filter_builder.dart';
import '../../domain/models/audio_effect_config.dart';
import 'playback_provider.dart';

final audioEffectProvider =
    NotifierProvider<AudioEffectNotifier, AudioEffectState>(
      AudioEffectNotifier.new,
    );

class AudioEffectState {
  AudioEffectState({AudioEffectConfig? config, this.errorMessage})
    : config = config ?? AudioEffectConfig.defaults;
  final AudioEffectConfig config;
  final String? errorMessage;
}

class AudioEffectNotifier extends Notifier<AudioEffectState> {
  int _revision = 0;
  Future<void> _pendingSave = Future.value();
  Future<void> _pendingFilter = Future.value();
  @override
  AudioEffectState build() {
    final revision = _revision;
    Future.microtask(() async {
      try {
        final config = await ref
            .read(settingsRepositoryProvider)
            .loadAudioEffectConfig();
        if (!ref.mounted || revision != _revision) return;
        state = AudioEffectState(config: config);
        await _apply(config);
      } catch (error) {
        _error(error);
      }
    });
    return AudioEffectState();
  }

  void _error(Object error) {
    if (ref.mounted) {
      state = AudioEffectState(
        config: state.config,
        errorMessage: '音效操作失败：$error',
      );
    }
  }

  Future<void> _apply(AudioEffectConfig config) {
    final audio = ref.read(audioPlayerServiceProvider);
    _pendingFilter = _pendingFilter
        .then((_) async {
          if (ref.mounted) {
            await audio.setDspHeadroom(computeDspHeadroomDb(config));
            await audio.setExclusiveAudio(config.exclusiveAudioMode);
            await audio.setAudioFilter(buildMpvAudioFilterGraph(config));
            await audio.setReplayGain(
              config.enabled && config.loudnessNormalization,
            );
          }
        })
        .catchError((Object error) => _error(error));
    return _pendingFilter;
  }

  Future<void> _update(AudioEffectConfig config) async {
    ++_revision;
    state = AudioEffectState(config: config);
    final settings = ref.read(settingsRepositoryProvider);
    _pendingSave = _pendingSave
        .then((_) => settings.saveAudioEffectConfig(config))
        .catchError((Object error) => _error(error));
    await Future.wait([_apply(config), _pendingSave]);
  }

  Future<void> setExclusiveAudioMode(bool value) =>
      _update(state.config.copyWith(exclusiveAudioMode: value));
  Future<void> setEnabled(bool value) =>
      _update(state.config.copyWith(enabled: value));
  Future<void> applyPreset(AudioEffectPreset preset) => _update(
    AudioEffectConfig.forPreset(
      preset,
      exclusiveAudioMode: state.config.exclusiveAudioMode,
    ),
  );
  Future<void> setStereoWidth(double value) =>
      _update(state.config.copyWith(stereoWidth: value));
  Future<void> setSpatialReverb(double value) =>
      _update(state.config.copyWith(spatialReverb: value));
  Future<void> setLoudnessNormalization(bool value) =>
      _update(state.config.copyWith(loudnessNormalization: value));
  Future<void> setEqBand(int index, double gain) {
    RangeError.checkValidIndex(index, state.config.eqGains);
    final gains = state.config.eqGains.toList()..[index] = gain;
    return _update(state.config.copyWith(eqGains: gains));
  }

  Future<void> reset() => _update(AudioEffectConfig.defaults);
}
