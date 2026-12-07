import '../platform/endpoint_volume_snapshot.dart';

class OtherAudioSessionsSnapshot {
  const OtherAudioSessionsSnapshot({
    this.audiblePids = const {},
    this.activeUnmutedPids = const {},
    this.activeAppNames = const [],
    this.allSessionPids = const {},
    this.smtcPlayingApps = const [],
    this.endpointVolume = const EndpointVolumeSnapshot(),
  });
  final Set<int> audiblePids, activeUnmutedPids, allSessionPids;
  final List<String> activeAppNames, smtcPlayingApps;
  final EndpointVolumeSnapshot endpointVolume;
}

class SmartExclusiveDecision {
  const SmartExclusiveDecision(this.shouldUseExclusive, this.hint);
  final bool shouldUseExclusive;
  final String hint;
}

class SmartExclusiveArbiter {
  SmartExclusiveArbiter({this.promoteTicks = 3, this.yieldCooldownTicks = 6})
    : assert(promoteTicks > 0),
      assert(yieldCooldownTicks >= 0);
  final int promoteTicks, yieldCooldownTicks;
  int _silentTicks = 0;
  int _cooldownTicks = 0;
  bool _exclusive = false;
  final Set<int> _baselineSilentPids = {};
  final Set<int> _baselineKnownPids = {};
  void reset() {
    _silentTicks = 0;
    _cooldownTicks = 0;
    _exclusive = false;
    _baselineSilentPids.clear();
    _baselineKnownPids.clear();
  }

  SmartExclusiveDecision evaluate({
    required bool isAppPlaying,
    required OtherAudioSessionsSnapshot snapshot,
  }) {
    if (!isAppPlaying) {
      reset();
      return const SmartExclusiveDecision(false, '智能独占待命：暂停播放中，已释放独占设备');
    }
    final needsAudio =
        snapshot.smtcPlayingApps.isNotEmpty ||
        snapshot.audiblePids.isNotEmpty ||
        (_exclusive &&
            (snapshot.activeUnmutedPids
                    .difference(_baselineSilentPids)
                    .isNotEmpty ||
                snapshot.allSessionPids
                    .difference(_baselineKnownPids)
                    .isNotEmpty));
    if (needsAudio) {
      final names = {...snapshot.smtcPlayingApps, ...snapshot.activeAppNames};
      final apps = names.isEmpty ? '未知应用' : names.join('、');
      if (_exclusive) {
        reset();
        _cooldownTicks = yieldCooldownTicks;
        return SmartExclusiveDecision(
          false,
          '智能独占已让出：检测到其他软件请求音频（$apps），已自动切回共享模式',
        );
      }
      _silentTicks = 0;
      if (_cooldownTicks > 0) _cooldownTicks--;
      return SmartExclusiveDecision(
        false,
        '智能独占待命：检测到其他软件需要音频（$apps），已自动走共享混音共存',
      );
    }
    if (_exclusive) {
      _baselineSilentPids.retainAll(snapshot.activeUnmutedPids);
      _baselineKnownPids.retainAll(snapshot.allSessionPids);
    } else {
      if (_cooldownTicks > 0) {
        _cooldownTicks--;
        return const SmartExclusiveDecision(false, '智能独占待命：共享混音缓冲中');
      }
      if (++_silentTicks < promoteTicks) {
        return const SmartExclusiveDecision(false, '智能独占检测中：等待其他音源静默确认…');
      }
      _baselineSilentPids.addAll(snapshot.activeUnmutedPids);
      _baselineKnownPids.addAll(snapshot.allSessionPids);
      _exclusive = true;
    }
    return const SmartExclusiveDecision(true, '智能独占已激活：当前仅本软件发声，已绕过系统混音器');
  }
}
