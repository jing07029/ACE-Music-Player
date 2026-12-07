import 'dart:async';
import 'dart:io';

import 'package:media_kit/media_kit.dart';

import '../../core/utils/audio_volume_math.dart';
import '../../domain/models/audio_signal_path.dart';
import 'audio_player_service.dart';

class MediaKitAudioPlayerService implements AudioPlayerService {
  final Player _player = Player();
  bool _disposed = false;
  double _userVolume = 0.8;
  bool _ducked = false;
  double _dspHeadroomDb = 0;
  double _systemCompensationDb = 0;
  bool _systemMuted = false;
  bool _exclusive = false, _allowSoftwareVolume = true, _replayGain = false;
  Future<void> _outputChange = Future.value();
  String _filterGraph = '';
  final _signals = StreamController<AudioSignalPath>.broadcast();
  final _devices = StreamController<List<AudioOutputDevice>>.broadcast();
  AudioSignalPath _signal = const AudioSignalPath();
  List<AudioOutputDevice> _deviceList = const [AudioOutputDevice.auto];
  final _subscriptions = <StreamSubscription<dynamic>>[];
  Timer? _refreshTimer;
  bool _refreshing = false;
  @override
  Stream<AudioSignalPath> get signalPathStream async* {
    unawaited(_ready);
    yield _signal;
    yield* _signals.stream;
  }

  @override
  Stream<List<AudioOutputDevice>> get audioDevicesStream async* {
    unawaited(_ready);
    yield _deviceList;
    yield* _devices.stream;
  }

  double _effectiveMpvVolume() => computeEffectiveMpvVolume(
    userVolume: _ducked ? _userVolume * 0.25 : _userVolume,
    exclusive: _exclusive,
    allowSoftwareVolume: _allowSoftwareVolume,
    dspHeadroomDb: _dspHeadroomDb,
    exclusiveSystemCompensationDb: _systemCompensationDb,
    exclusiveSystemMuted: _systemMuted,
  );

  Future<void> _changeOutput(Future<void> Function() change) {
    final result = _outputChange.then((_) async {
      if (_disposed) return;
      await _ready;
      if (!_disposed) await change();
    });
    _outputChange = result.catchError((Object _) {});
    return result;
  }

  double _sanitizeCompensation(double db) =>
      db.isFinite ? db.clamp(0.0, 60.0) : 0;

  Future<void> _writeVolume(double volume) {
    if (_player.platform case final NativePlayer native) {
      // Output changes have their own queue and can run during open or stop.
      return native.setVolume(volume, synchronized: false);
    }
    return _player.setVolume(volume);
  }

  void _scheduleRefresh() {
    if (_disposed) return;
    _refreshTimer?.cancel();
    _refreshTimer = Timer(const Duration(milliseconds: 80), () {
      unawaited(_refreshSignal());
    });
  }

  Future<void> _refreshSignal() async {
    if (_disposed || _refreshing) return;
    if (_player.platform case final NativePlayer native) {
      _refreshing = true;
      try {
        Future<String> read(String key) async {
          try {
            return await native.getProperty(key);
          } catch (_) {
            return '';
          }
        }

        Future<AudioFormatSnapshot> format(String key) async =>
            AudioFormatSnapshot(
              sampleRate: int.tryParse(await read('$key/samplerate')),
              channels: await read('$key/channels'),
              channelCount: int.tryParse(await read('$key/channel-count')),
              format: await read('$key/format'),
            );
        final source = await format('audio-params');
        final output = await format('audio-out-params');
        final driver = await read('current-ao');
        final device = await read('audio-device');
        final exclusive = await read('audio-exclusive');
        final filter = await read('af');
        final replayGain = await read('replaygain');
        final volume = double.tryParse(await read('volume'));
        if (_disposed) return;
        _signal = AudioSignalPath.evaluate(
          source: source,
          output: output,
          driver: driver,
          deviceName:
              _deviceList
                  .where((d) => d.name == device)
                  .firstOrNull
                  ?.description ??
              device,
          exclusiveActive:
              Platform.isWindows && _exclusive && exclusive == 'yes',
          dspActive: filter.isNotEmpty && filter != '[]',
          replayGainActive: replayGain.isNotEmpty && replayGain != 'no',
          softwareVolumeActive: volume == null || (volume - 100).abs() > 0.001,
        );
        _signals.add(_signal);
      } finally {
        _refreshing = false;
      }
    }
  }

  late final Future<void> _ready = _initialize();

  Future<void> _initialize() async {
    if (_player.platform case final NativePlayer native) {
      for (final entry in {
        'vid': 'no',
        'audio-display': 'no',
        'cache': 'no',
        'cache-on-disk': 'no',
        'audio-swresample-o': 'filter_size=128,phase_shift=12,cutoff=0.97,kaiser_beta=12,linear_interp=1,dither_method=triangular_hp',
        'audio-buffer': '0.5',
        'audio-pitch-correction': 'no',
        'audio-normalize-downmix': 'no',
        'audio-channels': 'auto',
        'gapless-audio': 'yes',
        'audio-stream-silence': 'yes',
        'volume-max': '100',
      }.entries) {
        try {
          await native.setProperty(entry.key, entry.value);
        } catch (_) {
          /* Platform may not support this option. */
        }
      }
      await _writeVolume(_effectiveMpvVolume());
      void devices(List<AudioDevice> value) {
        if (_disposed) return;
        final mapped = <String, AudioOutputDevice>{
          'auto': AudioOutputDevice.auto,
        };
        for (final d in value) {
          if (d.name != 'auto') {
            mapped[d.name] = AudioOutputDevice(
              name: d.name,
              description: d.description,
            );
          }
        }
        _deviceList = List.unmodifiable(mapped.values);
        _devices.add(_deviceList);
      }

      _subscriptions.add(_player.stream.audioDevices.listen(devices));
      devices(_player.state.audioDevices);
      _subscriptions.add(
        _player.stream.playing.listen((_) => _scheduleRefresh()),
      );
      _subscriptions.add(
        _player.stream.completed.listen((_) => _scheduleRefresh()),
      );
      for (final property in [
        'audio-params',
        'audio-out-params',
        'current-ao',
        'audio-device',
        'audio-exclusive',
        'af',
        'replaygain',
        'volume',
      ]) {
        try {
          await native.observeProperty(property, (_) async {
            _scheduleRefresh();
          });
        } catch (_) {
          /* Unsupported observation: refresh on playback changes. */
        }
      }
      _scheduleRefresh();
    }
  }

  /// Match video subsystem diagnostics, never broad substrings in file paths.
  static bool isNonFatalVideoError(String message) {
    final value = message.toLowerCase();
    if (RegExp(r'\b(audio|ao|af)\b').hasMatch(value) ||
        value.contains('failed to open') ||
        value.contains('failed to load') ||
        value.contains('no audio') ||
        value.contains('nothing to play')) {
      return false;
    }
    return RegExp(r'\b(video|vo|vd|mjpeg|attached)\b').hasMatch(value) &&
        RegExp(
          r'\b(decoder|decode|codec|output|display|stream|picture|cover)\b',
        ).hasMatch(value);
  }

  @override
  Stream<Duration> get positionStream => _player.stream.position;
  @override
  Stream<Duration> get durationStream => _player.stream.duration;
  @override
  Stream<bool> get playingStream => _player.stream.playing;
  @override
  Stream<bool> get completedStream => _player.stream.completed;
  @override
  Stream<double> get volumeStream =>
      _player.stream.volume.map((_) => _userVolume);
  @override
  Stream<String> get errorStream =>
      _player.stream.error.where((error) => !isNonFatalVideoError(error));
  @override
  Future<void> open(String filePath, {bool play = true}) async {
    if (!await File(filePath).exists()) {
      throw FileSystemException('音频文件不存在', filePath);
    }
    await _ready;
    await _player.open(Media(filePath), play: play);
  }

  @override
  Future<void> play() => _player.play();
  @override
  Future<void> pause() => _player.pause();
  @override
  Future<void> playOrPause() => _player.playOrPause();
  @override
  Future<void> seek(Duration position) => _player.seek(position);
  @override
  Future<void> setVolume(double volume) => _changeOutput(() async {
    _userVolume = volume.isFinite ? volume.clamp(0.0, 1.0) : 0.8;
    await _writeVolume(_effectiveMpvVolume());
  });

  @override
  Future<void> setDucked(bool ducked) => _changeOutput(() async {
    if (_ducked == ducked) return;
    _ducked = ducked;
    await _writeVolume(_effectiveMpvVolume());
  });

  @override
  Future<void> setDspHeadroom(double headroomDb) => _changeOutput(() async {
    _dspHeadroomDb = headroomDb.isFinite ? headroomDb.clamp(0.0, 14.0) : 0;
    if (!_exclusive) await _writeVolume(_effectiveMpvVolume());
  });

  @override
  Future<void> setAudioDevice(String deviceId) async {
    if (_disposed) return;
    await _ready;
    if (_player.platform case final NativePlayer native) {
      final id = deviceId.trim().isEmpty ? 'auto' : deviceId;
      if (await native.getProperty('audio-device') == id) return;
      try {
        await native.setProperty('audio-device', id);
      } catch (_) {
        await native.setProperty('audio-device', 'auto');
      }
      _scheduleRefresh();
    }
  }

  @override
  Future<void> setExclusiveAudio(
    bool enabled, {
    bool allowSoftwareVolume = true,
    double systemCompensationDb = 0.0,
    bool systemMuted = false,
  }) => _changeOutput(() async {
    if (!Platform.isWindows) return;
    if (_player.platform case final NativePlayer native) {
      final prevVol = _effectiveMpvVolume();
      final compensation = _sanitizeCompensation(systemCompensationDb);
      final nextVol = computeEffectiveMpvVolume(
        userVolume: _userVolume,
        exclusive: enabled,
        allowSoftwareVolume: allowSoftwareVolume,
        dspHeadroomDb: _dspHeadroomDb,
        exclusiveSystemCompensationDb: compensation,
        exclusiveSystemMuted: systemMuted,
      );
      // mpv can reconfigure the output while changing audio options.
      if (nextVol < prevVol) await _writeVolume(nextVol);
      if (enabled) {
        await native.setProperty('af', '');
        await native.setProperty('replaygain', 'no');
      }
      if (enabled != _exclusive) {
        final mode = enabled ? 'yes' : 'no';
        await native.setProperty('audio-exclusive', mode);
        if (await native.getProperty('audio-exclusive') != mode) {
          throw StateError('无法切换 WASAPI 输出模式');
        }
      }
      if (!enabled) {
        await native.setProperty('af', _filterGraph);
        await native.setProperty('replaygain', _replayGain ? 'track' : 'no');
      }
      if (enabled && nextVol >= prevVol) await _writeVolume(nextVol);
      // Filters and volume policy can change independently from the endpoint.
      if (enabled != _exclusive) {
        try {
          await native.command(['ao-reload']);
        } catch (_) {
          /* Safe fallback if idle or unsupported. */
        }
      }
      _exclusive = enabled;
      _allowSoftwareVolume = allowSoftwareVolume;
      _systemCompensationDb = compensation;
      _systemMuted = systemMuted;
      if (!enabled && nextVol > prevVol) await _writeVolume(nextVol);
      _scheduleRefresh();
    }
  });

  @override
  Future<void> setExclusiveSystemCompensation({
    double compensationDb = 0.0,
    bool muted = false,
  }) => _changeOutput(() async {
    if (!_exclusive || !_allowSoftwareVolume) return;
    final compensation = _sanitizeCompensation(compensationDb);
    if ((compensation - _systemCompensationDb).abs() <= 0.1 &&
        muted == _systemMuted) {
      return;
    }
    _systemCompensationDb = compensation;
    _systemMuted = muted;
    await _writeVolume(_effectiveMpvVolume());
    _scheduleRefresh();
  });

  @override
  Future<void> stop() => _player.stop();
  @override
  Future<void> setAudioFilter(String filterGraph) async {
    _filterGraph = filterGraph;
    if (_disposed) return;
    if (_player.platform case final NativePlayer native) {
      try {
        await _ready;
        if (_exclusive) return;
        await native.setProperty('af', filterGraph);
        _scheduleRefresh();
      } catch (_) {
        try {
          await native.setProperty('af', '');
        } catch (_) {
          /* Best effort bypass. */
        }
      }
    }
  }

  @override
  Future<void> setReplayGain(bool enabled) async {
    _replayGain = enabled;
    if (_disposed) return;
    if (_player.platform case final NativePlayer native) {
      try {
        await _ready;
        await native.setProperty('replaygain-clip', 'no');
        await native.setProperty('replaygain-preamp', '0');
        await native.setProperty('replaygain-fallback', '-3');
        if (_exclusive) return;
        await native.setProperty('replaygain', enabled ? 'track' : 'no');
        _scheduleRefresh();
      } catch (_) {
        try {
          await native.setProperty('replaygain', 'no');
        } catch (_) {
          /* Best effort bypass. */
        }
      }
    }
  }

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    _refreshTimer?.cancel();
    await _ready;
    await _outputChange;
    for (final sub in _subscriptions) {
      await sub.cancel();
    }
    await _player.dispose();
    await _signals.close();
    await _devices.close();
  }
}
