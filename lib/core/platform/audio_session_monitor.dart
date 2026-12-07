import 'dart:io';

import 'package:flutter/services.dart';

import '../utils/smart_exclusive_arbiter.dart';
import 'endpoint_volume_snapshot.dart';

export 'endpoint_volume_snapshot.dart';

abstract interface class AudioSessionMonitor {
  Future<EndpointVolumeSnapshot> queryEndpointVolume({String? audioDeviceId});

  Future<OtherAudioSessionsSnapshot> queryOtherActiveSessions({
    String? audioDeviceId,
  });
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

  @override
  Future<OtherAudioSessionsSnapshot> queryOtherActiveSessions({
    String? audioDeviceId,
  }) async {
    if (!Platform.isWindows) return const OtherAudioSessionsSnapshot();
    try {
      final data = await _channel.invokeMapMethod<String, dynamic>(
        'queryOtherActiveSessions',
        audioDeviceId,
      );
      return OtherAudioSessionsSnapshot(
        endpointVolume: _decodeEndpoint(data?['endpointVolume']),
        audiblePids: (data?['audiblePids'] as List? ?? []).cast<int>().toSet(),
        activeUnmutedPids: (data?['activeUnmutedPids'] as List? ?? [])
            .cast<int>()
            .toSet(),
        activeAppNames: (data?['activeAppNames'] as List? ?? []).cast<String>(),
        allSessionPids: (data?['allSessionPids'] as List? ?? [])
            .cast<int>()
            .toSet(),
        smtcPlayingApps: (data?['smtcPlayingApps'] as List? ?? [])
            .cast<String>(),
      );
    } on MissingPluginException {
      return const OtherAudioSessionsSnapshot();
    } on PlatformException {
      return const OtherAudioSessionsSnapshot();
    }
  }
}
