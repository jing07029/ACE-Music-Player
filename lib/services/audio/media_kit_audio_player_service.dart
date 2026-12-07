import 'dart:io';

import 'package:media_kit/media_kit.dart';

import 'audio_player_service.dart';

class MediaKitAudioPlayerService implements AudioPlayerService {
  final Player _player = Player();
  bool _disposed = false;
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
      _player.stream.volume.map((v) => (v / 100).clamp(0.0, 1.0));
  @override
  Stream<String> get errorStream => _player.stream.error;
  @override
  Future<void> open(String filePath, {bool play = true}) async {
    if (!await File(filePath).exists()) {
      throw FileSystemException('音频文件不存在', filePath);
    }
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
  Future<void> setVolume(double volume) =>
      _player.setVolume((volume.isFinite ? volume.clamp(0.0, 1.0) : 0.8) * 100);
  @override
  Future<void> stop() => _player.stop();
  @override
  Future<void> setAudioFilter(String filterGraph) async {
    if (_disposed) return;
    if (_player.platform case final NativePlayer native) {
      await native.setProperty('af', filterGraph);
    }
  }

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    await _player.dispose();
  }
}
