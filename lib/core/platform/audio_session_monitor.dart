import 'dart:io';

import 'package:flutter/services.dart';

import '../utils/smart_exclusive_arbiter.dart';

abstract interface class AudioSessionMonitor {
  Future<OtherAudioSessionsSnapshot> queryOtherActiveSessions({
    String? audioDeviceId,
  });
}

class NativeAudioSessionMonitor implements AudioSessionMonitor {
  static const _channel = MethodChannel('ace_music_player/audio_sessions');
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
