import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/models/track.dart';
import 'platform_service.dart';

final androidMediaBridgeProvider = Provider<AndroidMediaBridge>((ref) {
  final bridge = NativeAndroidMediaBridge();
  ref.onDispose(bridge.dispose);
  return bridge;
});

class AndroidMediaCommand {
  const AndroidMediaCommand(this.action, {this.positionMs});

  final String action;
  final int? positionMs;
}

abstract interface class AndroidMediaBridge {
  Stream<AndroidMediaCommand> get commandStream;
  Future<void> updatePlaybackState({
    required Track track,
    required bool isPlaying,
    required Duration position,
    required Duration duration,
  });
  Future<void> stopService();
}

class NativeAndroidMediaBridge implements AndroidMediaBridge {
  NativeAndroidMediaBridge() {
    if (PlatformService.isAndroid) _channel.setMethodCallHandler(_onMethodCall);
  }

  static const _channel = MethodChannel('ace_music_player/android_media');
  final _commands = StreamController<AndroidMediaCommand>.broadcast();

  Future<void> _onMethodCall(MethodCall call) async {
    if (call.method != 'onMediaAction') return;
    final arguments = call.arguments;
    if (arguments is! Map || arguments['action'] is! String) return;
    _commands.add(
      AndroidMediaCommand(
        arguments['action'] as String,
        positionMs: (arguments['positionMs'] as num?)?.toInt(),
      ),
    );
  }

  @override
  Stream<AndroidMediaCommand> get commandStream => _commands.stream;

  @override
  Future<void> updatePlaybackState({
    required Track track,
    required bool isPlaying,
    required Duration position,
    required Duration duration,
  }) async {
    if (!PlatformService.isAndroid) return;
    await _channel.invokeMethod<void>('updatePlaybackState', {
      'trackId': track.id,
      'title': track.title,
      'artist': track.artist,
      'album': track.album,
      'coverPath': track.coverCachePath,
      'isPlaying': isPlaying,
      'positionMs': position.inMilliseconds,
      'durationMs': duration.inMilliseconds,
    });
  }

  @override
  Future<void> stopService() async {
    if (PlatformService.isAndroid) {
      await _channel.invokeMethod<void>('stopService');
    }
  }

  void dispose() {
    if (PlatformService.isAndroid) _channel.setMethodCallHandler(null);
    unawaited(_commands.close());
  }
}
