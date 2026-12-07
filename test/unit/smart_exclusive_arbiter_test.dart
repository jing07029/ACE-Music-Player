import 'package:flutter_test/flutter_test.dart';
import 'package:ace_music_player/core/utils/smart_exclusive_arbiter.dart';

void main() {
  const quiet = OtherAudioSessionsSnapshot();
  const baseline = OtherAudioSessionsSnapshot(activeUnmutedPids: {10});
  const audible = OtherAudioSessionsSnapshot(
    audiblePids: {20},
    activeUnmutedPids: {20},
    activeAppNames: ['chrome.exe'],
  );
  test('requires two quiet ticks; audible audio resets promotion', () {
    final a = SmartExclusiveArbiter();
    expect(
      a.evaluate(isAppPlaying: true, snapshot: quiet).shouldUseExclusive,
      false,
    );
    expect(
      a.evaluate(isAppPlaying: true, snapshot: audible).shouldUseExclusive,
      false,
    );
    expect(
      a.evaluate(isAppPlaying: true, snapshot: quiet).shouldUseExclusive,
      false,
    );
    expect(
      a.evaluate(isAppPlaying: true, snapshot: quiet).shouldUseExclusive,
      true,
    );
    final d = a.evaluate(isAppPlaying: true, snapshot: audible);
    expect(d.shouldUseExclusive, false);
    expect(d.hint, contains('chrome.exe'));
  });
  test('pause releases immediately and reset requires fresh debounce', () {
    final a = SmartExclusiveArbiter(promoteTicks: 1);
    expect(
      a.evaluate(isAppPlaying: true, snapshot: quiet).shouldUseExclusive,
      true,
    );
    expect(
      a.evaluate(isAppPlaying: false, snapshot: quiet).shouldUseExclusive,
      false,
    );
    a.reset();
    expect(
      a.evaluate(isAppPlaying: true, snapshot: quiet).shouldUseExclusive,
      true,
    );
  });
  test(
    'silent baseline stays exclusive; new session yields even without peak',
    () {
      final a = SmartExclusiveArbiter(promoteTicks: 1);
      a.evaluate(isAppPlaying: true, snapshot: baseline);
      expect(
        a.evaluate(isAppPlaying: true, snapshot: baseline).shouldUseExclusive,
        true,
      );
      expect(
        a
            .evaluate(
              isAppPlaying: true,
              snapshot: const OtherAudioSessionsSnapshot(
                activeUnmutedPids: {10, 30},
              ),
            )
            .shouldUseExclusive,
        false,
      );
    },
  );
  test('baseline session disappearing then restarting yields', () {
    final a = SmartExclusiveArbiter(promoteTicks: 1);
    a.evaluate(isAppPlaying: true, snapshot: baseline);
    expect(
      a.evaluate(isAppPlaying: true, snapshot: quiet).shouldUseExclusive,
      true,
    );
    expect(
      a.evaluate(isAppPlaying: true, snapshot: baseline).shouldUseExclusive,
      false,
    );
  });
}
