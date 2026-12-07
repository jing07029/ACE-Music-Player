import 'dart:io';
import 'dart:math' as math;

import 'package:media_kit/media_kit.dart';

import 'audio_player_service.dart';

class MediaKitAudioPlayerService implements AudioPlayerService {
  final Player _player = Player();
  bool _disposed = false;
  double _userVolume = 0.8;
  double _dspHeadroomDb = 0;
  double _effectiveMpvVolume() =>
      _userVolume * 100 * math.pow(10.0, -_dspHeadroomDb / 60.0);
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
      await _player.setVolume(_effectiveMpvVolume());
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
  Future<void> setVolume(double volume) async {
    _userVolume = volume.isFinite ? volume.clamp(0.0, 1.0) : 0.8;
    await _ready;
    if (!_disposed) await _player.setVolume(_effectiveMpvVolume());
  }

  @override
  Future<void> setDspHeadroom(double headroomDb) async {
    _dspHeadroomDb = headroomDb.isFinite ? headroomDb.clamp(0.0, 14.0) : 0;
    await _ready;
    if (!_disposed) await _player.setVolume(_effectiveMpvVolume());
  }

  @override
  Future<void> setExclusiveAudio(bool enabled) async {
    if (!Platform.isWindows || _disposed) return;
    await _ready;
    if (_player.platform case final NativePlayer native) {
      try {
        await native.setProperty('audio-exclusive', enabled ? 'yes' : 'no');
      } catch (_) {
        try {
          await native.setProperty('audio-exclusive', 'no');
        } catch (_) {
          /* Device unavailable. */
        }
      }
    }
  }

  @override
  Future<void> stop() => _player.stop();
  @override
  Future<void> setAudioFilter(String filterGraph) async {
    if (_disposed) return;
    if (_player.platform case final NativePlayer native) {
      try {
        await _ready;
        await native.setProperty('af', filterGraph);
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
    if (_disposed) return;
    if (_player.platform case final NativePlayer native) {
      try {
        await _ready;
        await native.setProperty('replaygain-clip', 'no');
        await native.setProperty('replaygain-preamp', '0');
        await native.setProperty('replaygain-fallback', '-3');
        await native.setProperty('replaygain', enabled ? 'track' : 'no');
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
    await _player.dispose();
  }
}
