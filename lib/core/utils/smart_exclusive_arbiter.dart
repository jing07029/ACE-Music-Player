class OtherAudioSessionsSnapshot {
  const OtherAudioSessionsSnapshot({
    this.audiblePids = const {},
    this.activeUnmutedPids = const {},
    this.activeAppNames = const [],
  });
  final Set<int> audiblePids, activeUnmutedPids;
  final List<String> activeAppNames;
}

class SmartExclusiveDecision {
  const SmartExclusiveDecision(this.shouldUseExclusive, this.hint);
  final bool shouldUseExclusive;
  final String hint;
}

class SmartExclusiveArbiter {
  SmartExclusiveArbiter({this.promoteTicks = 2}) : assert(promoteTicks > 0);
  final int promoteTicks;
  int _silentTicks = 0;
  bool _exclusive = false;
  final Set<int> _baselineSilentPids = {};
  void reset() {
    _silentTicks = 0;
    _exclusive = false;
    _baselineSilentPids.clear();
  }

  SmartExclusiveDecision evaluate({
    required bool isAppPlaying,
    required OtherAudioSessionsSnapshot snapshot,
  }) {
    if (!isAppPlaying) {
      reset();
      return const SmartExclusiveDecision(false, '智能独占待命：暂停播放中，已释放独占设备');
    }
    final apps = snapshot.activeAppNames.isEmpty
        ? '未知应用'
        : snapshot.activeAppNames.join('、');
    if (_exclusive) {
      _baselineSilentPids.retainAll(snapshot.activeUnmutedPids);
      if (snapshot.audiblePids.isNotEmpty ||
          snapshot.activeUnmutedPids
              .difference(_baselineSilentPids)
              .isNotEmpty) {
        reset();
        return SmartExclusiveDecision(
          false,
          '智能独占已让出：检测到其他软件请求音频（$apps），已自动切回共享模式',
        );
      }
    } else {
      if (snapshot.audiblePids.isNotEmpty) {
        reset();
        return SmartExclusiveDecision(
          false,
          '智能独占待命：检测到其他软件正在发声（$apps），已自动走共享混音共存',
        );
      }
      if (++_silentTicks < promoteTicks) {
        return const SmartExclusiveDecision(false, '智能独占检测中：等待其他音源静默确认…');
      }
      _baselineSilentPids.addAll(snapshot.activeUnmutedPids);
      _exclusive = true;
    }
    return const SmartExclusiveDecision(true, '智能独占已激活：当前仅本软件发声，已绕过系统混音器');
  }
}
