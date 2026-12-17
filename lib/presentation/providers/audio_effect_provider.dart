import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/platform/audio_session_monitor.dart';
import '../../core/utils/audio_filter_builder.dart';
import '../../core/utils/audio_volume_math.dart';
import '../../domain/models/audio_effect_config.dart';
import '../../domain/models/audio_signal_path.dart';
import 'playback_provider.dart';

final audioSessionMonitorProvider = Provider<AudioSessionMonitor>(
  (ref) => NativeAudioSessionMonitor(),
);

final windowsAudioOutputProvider = Provider<bool>((ref) => Platform.isWindows);

final audioEffectProvider =
    NotifierProvider<AudioEffectNotifier, AudioEffectState>(
      AudioEffectNotifier.new,
    );

class AudioEffectState {
  AudioEffectState({
    AudioEffectConfig? config,
    this.errorMessage,
    this.effectiveExclusiveActive = false,
    this.signalPath = const AudioSignalPath(),
    this.audioDevices = const [AudioOutputDevice.auto],
  }) : config = config ?? AudioEffectConfig.defaults;
  final bool effectiveExclusiveActive;
  final AudioSignalPath signalPath;
  final List<AudioOutputDevice> audioDevices;
  final AudioEffectConfig config;
  final String? errorMessage;
  bool get isVolumeLocked =>
      effectiveExclusiveActive && !config.exclusiveSoftwareVolume;
}

class AudioEffectNotifier extends Notifier<AudioEffectState> {
  int _revision = 0;
  String? _appliedDevice;
  List<({String id, String description})>? _deviceSignature;
  Timer? _deviceRefreshTimer;
  bool _hasConfig = false;

  bool _usesExclusive(AudioEffectConfig config) =>
      ref.read(windowsAudioOutputProvider) &&
      config.exclusiveMode == AudioExclusiveMode.always;

  Future<void> _pendingSave = Future.value();
  Future<void> _pendingFilter = Future.value();
  @override
  AudioEffectState build() {
    final audio = ref.read(audioPlayerServiceProvider);
    final signal = audio.signalPathStream.listen((path) {
      state = AudioEffectState(
        effectiveExclusiveActive: state.effectiveExclusiveActive,
        config: state.config,
        signalPath: path,
        audioDevices: state.audioDevices,
        errorMessage: state.errorMessage,
      );
    });
    final devices = audio.audioDevicesStream.listen((value) {
      final signature = [
        for (final device in value)
          (id: device.name, description: device.description),
      ]..sort((a, b) => a.id.compareTo(b.id));
      if (listEquals(_deviceSignature, signature)) return;
      _deviceSignature = signature;
      state = AudioEffectState(
        effectiveExclusiveActive: state.effectiveExclusiveActive,
        config: state.config,
        signalPath: state.signalPath,
        audioDevices: List.unmodifiable(value),
        errorMessage: state.errorMessage,
      );
      if (ref.read(windowsAudioOutputProvider)) {
        _deviceRefreshTimer?.cancel();
        _deviceRefreshTimer = Timer(const Duration(milliseconds: 120), () {
          if (ref.mounted && _hasConfig) unawaited(_apply(state.config));
        });
      }
    });
    ref.onDispose(() {
      _deviceRefreshTimer?.cancel();
      unawaited(signal.cancel());
      unawaited(devices.cancel());
    });
    final revision = _revision;
    Future.microtask(() async {
      try {
        final config = await ref
            .read(settingsRepositoryProvider)
            .loadAudioEffectConfig();
        if (!ref.mounted || revision != _revision) return;
        _hasConfig = true;
        state = AudioEffectState(
          effectiveExclusiveActive: state.effectiveExclusiveActive,
          config: config,
          signalPath: state.signalPath,
          audioDevices: state.audioDevices,
        );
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
        effectiveExclusiveActive: state.effectiveExclusiveActive,
        config: state.config,
        signalPath: state.signalPath,
        audioDevices: state.audioDevices,
        errorMessage: '音效操作失败：$error',
      );
    }
  }

  Future<void> _apply(AudioEffectConfig config) {
    final audio = ref.read(audioPlayerServiceProvider);
    bool current() => ref.mounted && identical(state.config, config);

    _pendingFilter = _pendingFilter
        .then((_) async {
          if (!current()) return;
          final windows = ref.read(windowsAudioOutputProvider);
          final exclusive = _usesExclusive(config);
          final deviceId =
              windows &&
                  _deviceSignature != null &&
                  !state.audioDevices.any(
                    (device) => device.name == config.audioDeviceId,
                  )
              ? 'auto'
              : config.audioDeviceId;
          final endpoint = windows
              ? await ref
                    .read(audioSessionMonitorProvider)
                    .queryEndpointVolume(audioDeviceId: deviceId)
              : const EndpointVolumeSnapshot();
          if (!current()) return;

          // Keep the shared DSP settings ready while the service bypasses them in exclusive mode.
          await audio.setDspHeadroom(
            computeDspHeadroomDb(config, exclusiveActive: false),
          );
          await audio.setAudioFilter(
            buildMpvAudioFilterGraph(config, exclusiveActive: false),
          );
          await audio.setReplayGain(
            config.enabled && config.loudnessNormalization,
          );
          if (_appliedDevice != deviceId) {
            await audio.setAudioDevice(deviceId);
            _appliedDevice = deviceId;
          }
          if (!windows) return;

          final mixRate = endpoint.hasValidMixSampleRate
              ? endpoint.mixSampleRate
              : null;
          Future<void> useSharedOutput() async {
            await audio.setSharedOutputTarget(
              mixSampleRate: mixRate,
              limiterHeadroomDb: windowsSharedLimiterHeadroomDb,
            );
            await audio.setExclusiveAudio(
              false,
              allowSoftwareVolume: config.exclusiveSoftwareVolume,
              sharedMixSampleRate: mixRate,
            );
          }

          if (!exclusive) {
            await useSharedOutput();
          } else {
            try {
              await audio.setExclusiveAudio(
                true,
                allowSoftwareVolume: config.exclusiveSoftwareVolume,
                systemCompensationDb: endpoint.exclusiveCompensationDb,
                systemMuted: endpoint.exclusiveSystemMuted,
              );
            } catch (error) {
              if (!current()) return;
              final fallback = config.copyWith(
                exclusiveMode: AudioExclusiveMode.off,
              );
              final save = _save(fallback);
              _setOutputState(
                false,
                config: fallback,
                error: '独占开启失败，正在恢复共享模式（$error）',
              );
              try {
                await useSharedOutput();
                if (ref.mounted && identical(state.config, fallback)) {
                  _setOutputState(false, error: '独占开启失败，已回退共享模式（$error）');
                }
              } catch (fallbackError) {
                if (ref.mounted && identical(state.config, fallback)) {
                  _setOutputState(
                    false,
                    error: '独占开启失败（$error），恢复共享模式失败（$fallbackError）',
                  );
                }
              }
              await save;
              return;
            }
          }
          if (ref.mounted) {
            _setOutputState(exclusive, error: state.errorMessage);
          }
        })
        .catchError((Object error) => _error(error));
    return _pendingFilter;
  }

  void _setOutputState(
    bool exclusive, {
    AudioEffectConfig? config,
    String? error,
  }) {
    state = AudioEffectState(
      effectiveExclusiveActive: exclusive,
      config: config ?? state.config,
      signalPath: state.signalPath,
      audioDevices: state.audioDevices,
      errorMessage: error,
    );
  }

  Future<void> _save(AudioEffectConfig config) {
    final settings = ref.read(settingsRepositoryProvider);
    _pendingSave = _pendingSave
        .then((_) => settings.saveAudioEffectConfig(config))
        .catchError((Object error) => _error(error));
    return _pendingSave;
  }

  Future<void> _update(AudioEffectConfig config) async {
    ++_revision;
    _hasConfig = true;
    _setOutputState(state.effectiveExclusiveActive, config: config);
    await Future.wait([_apply(config), _save(config)]);
  }

  Future<void> setAudioDevice(String id) => _update(
    state.config.copyWith(audioDeviceId: id.trim().isEmpty ? 'auto' : id),
  );
  Future<void> setExclusiveSoftwareVolume(bool allow) =>
      _update(state.config.copyWith(exclusiveSoftwareVolume: allow));
  Future<void> setExclusiveMode(AudioExclusiveMode mode) =>
      _update(state.config.copyWith(exclusiveMode: mode));
  Future<void> setExclusiveAudioMode(bool value) => setExclusiveMode(
    value ? AudioExclusiveMode.always : AudioExclusiveMode.off,
  );
  Future<void> setEnabled(bool value) =>
      _update(state.config.copyWith(enabled: value));
  Future<void> applyPreset(AudioEffectPreset preset) => _update(
    AudioEffectConfig.forPreset(
      preset,
      exclusiveAudioMode: state.config.exclusiveAudioMode,
    ).copyWith(
      exclusiveMode: state.config.exclusiveMode,
      audioDeviceId: state.config.audioDeviceId,
      exclusiveSoftwareVolume: state.config.exclusiveSoftwareVolume,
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
