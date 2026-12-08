import 'dart:io';

import 'package:flutter/services.dart';

import 'endpoint_volume_snapshot.dart';

export 'endpoint_volume_snapshot.dart';

abstract interface class AudioSessionMonitor {
  Future<EndpointVolumeSnapshot> queryEndpointVolume({String? audioDeviceId});
}

class NativeAudioSessionMonitor implements AudioSessionMonitor {
  static const _channel = MethodChannel('ace_music_player/audio_sessions');

  EndpointVolumeSnapshot _decodeEndpoint(Object? data) {
    if (data is! Map) return const EndpointVolumeSnapshot();
    return EndpointVolumeSnapshot(
      available: data['available'] == true,
      hasHardwareVolume: data['hasHardwareVolume'] == true,
      muted: data['muted'] == true,
      scalar: (data['scalar'] as num?)?.toDouble() ?? 1.0,
      levelDb: (data['levelDb'] as num?)?.toDouble() ?? 0.0,
      mixSampleRate: data['mixSampleRate'] is int
          ? data['mixSampleRate'] as int
          : 0,
      mixChannels: data['mixChannels'] is int ? data['mixChannels'] as int : 0,
      mixBitsPerSample: data['mixBitsPerSample'] is int
          ? data['mixBitsPerSample'] as int
          : 0,
      mixIsFloat: data['mixIsFloat'] == true,
    );
  }

  @override
  Future<EndpointVolumeSnapshot> queryEndpointVolume({
    String? audioDeviceId,
  }) async {
    if (!Platform.isWindows) return const EndpointVolumeSnapshot();
    try {
      return _decodeEndpoint(
        await _channel.invokeMapMethod<String, dynamic>(
          'queryEndpointVolume',
          audioDeviceId,
        ),
      );
    } on MissingPluginException {
      return const EndpointVolumeSnapshot();
    } on PlatformException {
      return const EndpointVolumeSnapshot();
    }
  }
}
