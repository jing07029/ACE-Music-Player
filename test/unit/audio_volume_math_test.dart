import 'package:ace_music_player/core/platform/endpoint_volume_snapshot.dart';
import 'package:ace_music_player/core/utils/audio_volume_math.dart';
import 'package:flutter_test/flutter_test.dart';

double volume({
  double user = 0.65,
  bool exclusive = true,
  bool allow = true,
  double headroom = 0,
  double compensation = 0,
  double limiterHeadroom = 0,
  bool muted = false,
}) => computeEffectiveMpvVolume(
  userVolume: user,
  exclusive: exclusive,
  allowSoftwareVolume: allow,
  dspHeadroomDb: headroom,
  sharedLimiterHeadroomDb: limiterHeadroom,
  exclusiveSystemCompensationDb: compensation,
  exclusiveSystemMuted: muted,
);

void main() {
  test('application mute wins in shared, adjustable and locked modes', () {
    for (final exclusive in [false, true]) {
      for (final allow in [false, true]) {
        expect(volume(user: 0, exclusive: exclusive, allow: allow), 0);
      }
    }
    expect(volume(allow: false, muted: true, compensation: 18), 100);
  });

  test('hardware volume needs no compensation and unity stays exact', () {
    const endpoint = EndpointVolumeSnapshot(
      available: true,
      hasHardwareVolume: true,
      muted: true,
      levelDb: -18,
    );
    expect(endpoint.exclusiveCompensationDb, 0);
    expect(endpoint.exclusiveSystemMuted, false);
    expect(
      volume(compensation: endpoint.exclusiveCompensationDb),
      volume(exclusive: false),
    );
    expect(volume(user: 1), 100);
  });

  test('software-only endpoint dB is matched and endpoint mute is honored', () {
    const endpoint = EndpointVolumeSnapshot(available: true, levelDb: -18);
    const mutedEndpoint = EndpointVolumeSnapshot(available: true, muted: true);
    expect(endpoint.exclusiveCompensationDb, 18);
    expect(
      volume(user: 1, compensation: endpoint.exclusiveCompensationDb),
      closeTo(50.11872336, 1e-8),
    );
    expect(volume(muted: mutedEndpoint.exclusiveSystemMuted), 0);
    expect(volume(exclusive: false, muted: true), 65);
    expect(volume(exclusive: false, headroom: 18), closeTo(32.57717019, 1e-8));
  });

  test(
    'shared limiter and EQ headroom take the maximum, with exclusive bypass',
    () {
      const limiter = windowsSharedLimiterHeadroomDb;
      final attenuated = volume(
        user: 1,
        exclusive: false,
        limiterHeadroom: limiter,
      );
      expect(attenuated, closeTo(97.7237221, 1e-7));
      expect(
        volume(
          user: 1,
          exclusive: false,
          headroom: 0.3,
          limiterHeadroom: limiter,
        ),
        attenuated,
      );
      expect(
        volume(
          user: 1,
          exclusive: false,
          headroom: 4.4,
          limiterHeadroom: limiter,
        ),
        volume(user: 1, exclusive: false, headroom: 4.4),
      );
      expect(volume(user: 1, limiterHeadroom: limiter), 100.0);
      expect(volume(user: 0, exclusive: false, limiterHeadroom: limiter), 0.0);
    },
  );

  test('out of range and nonfinite input are sanitized', () {
    expect(volume(user: double.nan, compensation: double.infinity), 80);
    expect(
      volume(user: double.infinity, exclusive: false, headroom: double.nan),
      80,
    );
    expect(volume(user: -2, allow: false), 0);
    expect(volume(user: 2, compensation: -18), 100);
    expect(volume(user: 2, compensation: 200), 10);
    expect(
      const EndpointVolumeSnapshot(
        available: true,
        levelDb: -90,
      ).exclusiveCompensationDb,
      60,
    );
    expect(
      const EndpointVolumeSnapshot(
        available: true,
        levelDb: double.negativeInfinity,
      ).exclusiveCompensationDb,
      0,
    );
  });
}
