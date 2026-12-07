import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/platform/audio_session_monitor.dart';
import '../../core/utils/audio_filter_builder.dart';
import '../../core/utils/smart_exclusive_arbiter.dart';
import '../../domain/models/audio_effect_config.dart';
import '../../domain/models/audio_signal_path.dart';
import 'playback_provider.dart';

final audioSessionMonitorProvider = Provider<AudioSessionMonitor>(
  (ref) => NativeAudioSessionMonitor(),
);

final audioEffectProvider =
    NotifierProvider<AudioEffectNotifier, AudioEffectState>(
      AudioEffectNotifier.new,
    );

class AudioEffectState {
  AudioEffectState({
    AudioEffectConfig? config,
    this.errorMessage,
    this.effectiveExclusiveActive = false,
    this.smartExclusiveHint,
    AudioSignalPath signalPath = const AudioSignalPath(),
    this.audioDevices = const [AudioOutputDevice.auto],
  }) : config = config ?? AudioEffectConfig.defaults,
       signalPath = smartExclusiveHint == signalPath.smartExclusiveHint
           ? signalPath
           : signalPath.withSmartExclusiveHint(smartExclusiveHint);
  final bool effectiveExclusiveActive;
  final String? smartExclusiveHint;
  final AudioSignalPath signalPath;
  final List<AudioOutputDevice> audioDevices;
  final AudioEffectConfig config;
  final String? errorMessage;
  bool get isVolumeLocked =>
      effectiveExclusiveActive && !config.exclusiveSoftwareVolume;
}

class AudioEffectNotifier extends Notifier<AudioEffectState> {
  int _revision = 0;
  Timer? _timer;
  final _arbiter = SmartExclusiveArbiter();
  bool _querying = false;
  int _monitorGeneration = 0;
  bool? _appliedExclusive;
  AudioExclusiveMode? _appliedExclusiveMode;
  String? _appliedDevice;
  bool? _appliedSoftwareVolume;

  void _configureMonitor() {
    _timer?.cancel();
    _timer = null;
    ++_monitorGeneration;
    _arbiter.reset();
    if (state.config.exclusiveMode == AudioExclusiveMode.autoWhenSolo) {
      _timer = Timer.periodic(
        const Duration(milliseconds: 900),
        (_) => unawaited(_tick()),
      );
    }
  }

  Future<void> _tick({bool playbackChanged = false}) async {
    if (!ref.mounted ||
        state.config.exclusiveMode != AudioExclusiveMode.autoWhenSolo) {
      return;
    }
    if (playbackChanged) ++_monitorGeneration;
    final playing = ref.read(playbackProvider).isPlaying;
    if (_querying && playing) return;
    final generation = _monitorGeneration;
    final revision = _revision;
    try {
      OtherAudioSessionsSnapshot snapshot = const OtherAudioSessionsSnapshot();
      if (playing) {
        if (playbackChanged) {
          return; // Only periodic samples count toward promotion.
        }
        _querying = true;
        snapshot = await ref
            .read(audioSessionMonitorProvider)
            .queryOtherActiveSessions(
              audioDeviceId: state.config.audioDeviceId,
            );
      }
      if (!ref.mounted ||
          generation != _monitorGeneration ||
          revision != _revision ||
          playing != ref.read(playbackProvider).isPlaying) {
        return;
      }
      final decision = _arbiter.evaluate(
        isAppPlaying: playing,
        snapshot: snapshot,
      );
      final changed =
          decision.shouldUseExclusive != state.effectiveExclusiveActive;
      state = AudioEffectState(
        config: state.config,
        signalPath: state.signalPath,
        audioDevices: state.audioDevices,
        effectiveExclusiveActive: decision.shouldUseExclusive,
        smartExclusiveHint: decision.hint,
      );
      final config = state.config;
      if (changed || _appliedExclusive != decision.shouldUseExclusive) {
        await _apply(config);
      } else if (decision.shouldUseExclusive &&
          config.exclusiveSoftwareVolume &&
          snapshot.endpointVolume.available) {
        final endpoint = snapshot.endpointVolume;
        final audio = ref.read(audioPlayerServiceProvider);
        _pendingFilter = _pendingFilter
            .then((_) async {
              if (!ref.mounted ||
                  generation != _monitorGeneration ||
                  revision != _revision ||
                  !state.effectiveExclusiveActive) {
                return;
              }
              await audio.setExclusiveSystemCompensation(
                compensationDb: endpoint.exclusiveCompensationDb,
                muted: endpoint.exclusiveSystemMuted,
              );
            })
            .catchError((Object error) => _error(error));
        await _pendingFilter;
      }
    } catch (error) {
      _arbiter.reset();
      _error(error);
    } finally {
      if (playing) _querying = false;
    }
  }

  Future<void> _pendingSave = Future.value();
  Future<void> _pendingFilter = Future.value();
  @override
  AudioEffectState build() {
    final audio = ref.read(audioPlayerServiceProvider);
    final signal = audio.signalPathStream.listen((path) {
      state = AudioEffectState(
        effectiveExclusiveActive: state.effectiveExclusiveActive,
        smartExclusiveHint: state.smartExclusiveHint,
        config: state.config,
        signalPath: path,
        audioDevices: state.audioDevices,
        errorMessage: state.errorMessage,
      );
    });
    final devices = audio.audioDevicesStream.listen((value) {
      state = AudioEffectState(
        effectiveExclusiveActive: state.effectiveExclusiveActive,
        smartExclusiveHint: state.smartExclusiveHint,
        config: state.config,
        signalPath: state.signalPath,
        audioDevices: List.unmodifiable(value),
        errorMessage: state.errorMessage,
      );
    });
    ref.listen(
      playbackProvider.select((s) => s.isPlaying),
      (_, _) => unawaited(_tick(playbackChanged: true)),
    );
    ref.onDispose(() {
      _timer?.cancel();
      ++_monitorGeneration;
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
        state = AudioEffectState(
          effectiveExclusiveActive:
              config.exclusiveMode == AudioExclusiveMode.always,
          config: config,
          signalPath: state.signalPath,
          audioDevices: state.audioDevices,
        );
        _configureMonitor();
        await _apply(config);
        await _tick(playbackChanged: true);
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
        smartExclusiveHint: state.smartExclusiveHint,
        config: state.config,
        signalPath: state.signalPath,
        audioDevices: state.audioDevices,
        errorMessage: '音效操作失败：$error',
      );
    }
  }

  Future<void> _apply(AudioEffectConfig config) {
    final audio = ref.read(audioPlayerServiceProvider);
    final exclusive = state.effectiveExclusiveActive;
    bool current() =>
        ref.mounted &&
        identical(state.config, config) &&
        state.effectiveExclusiveActive == exclusive;

    _pendingFilter = _pendingFilter
        .then((_) async {
          if (!current()) return;
          final deviceChanged = _appliedDevice != config.audioDeviceId;
          if (!exclusive || (_appliedExclusive == true && deviceChanged)) {
            // Cache the shared-mode processing before releasing exclusive output.
            await audio.setAudioFilter(
              buildMpvAudioFilterGraph(config, exclusiveActive: false),
            );
            await audio.setDspHeadroom(
              computeDspHeadroomDb(config, exclusiveActive: false),
            );
            await audio.setReplayGain(
              config.enabled && config.loudnessNormalization,
            );
            if (_appliedExclusive != false) {
              await audio.setExclusiveAudio(false);
              _appliedExclusive = false;
            }
          }
          if (deviceChanged) {
            await audio.setAudioDevice(config.audioDeviceId);
            _appliedDevice = config.audioDeviceId;
          }
          final softwareVolume = config.exclusiveSoftwareVolume;
          if (exclusive &&
              (_appliedExclusive != true ||
                  _appliedExclusiveMode != config.exclusiveMode ||
                  _appliedSoftwareVolume != softwareVolume) &&
              current()) {
            final endpoint = await ref
                .read(audioSessionMonitorProvider)
                .queryEndpointVolume(audioDeviceId: config.audioDeviceId);
            if (!current()) return;
            await audio.setExclusiveAudio(
              true,
              allowSoftwareVolume: softwareVolume,
              systemCompensationDb: endpoint.exclusiveCompensationDb,
              systemMuted: endpoint.exclusiveSystemMuted,
            );
            _appliedExclusive = true;
            _appliedExclusiveMode = config.exclusiveMode;
            _appliedSoftwareVolume = softwareVolume;
          }
        })
        .catchError((Object error) => _error(error));
    return _pendingFilter;
  }

  Future<void> _update(AudioEffectConfig config) async {
    ++_revision;
    final monitorChanged =
        config.exclusiveMode != state.config.exclusiveMode ||
        config.audioDeviceId != state.config.audioDeviceId;
    final effective =
        config.exclusiveMode == AudioExclusiveMode.always ||
        (config.exclusiveMode == AudioExclusiveMode.autoWhenSolo &&
            !monitorChanged &&
            state.effectiveExclusiveActive);
    state = AudioEffectState(
      effectiveExclusiveActive: effective,
      smartExclusiveHint:
          config.exclusiveMode == AudioExclusiveMode.autoWhenSolo
          ? state.smartExclusiveHint
          : null,
      config: config,
      signalPath: state.signalPath,
      audioDevices: state.audioDevices,
    );
    if (monitorChanged) _configureMonitor();
    final settings = ref.read(settingsRepositoryProvider);
    _pendingSave = _pendingSave
        .then((_) => settings.saveAudioEffectConfig(config))
        .catchError((Object error) => _error(error));
    await Future.wait([_apply(config), _pendingSave]);
    await _tick(playbackChanged: true);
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
