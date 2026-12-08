import 'dart:math' as math;

const double windowsSharedLimiterHeadroomDb = 0.6;

double computeEffectiveMpvVolume({
  required double userVolume,
  required bool exclusive,
  required bool allowSoftwareVolume,
  required double dspHeadroomDb,
  double sharedLimiterHeadroomDb = 0.0,
  double exclusiveSystemCompensationDb = 0.0,
  bool exclusiveSystemMuted = false,
}) {
  final volume = userVolume.isFinite ? userVolume.clamp(0.0, 1.0) : 0.8;
  if (volume == 0) return 0.0;
  if (exclusive && !allowSoftwareVolume) return 100.0;
  if (exclusive && exclusiveSystemMuted) return 0.0;

  double sanitize(double db) => db.isFinite ? db.clamp(0.0, 60.0) : 0.0;
  final attenuation = exclusive
      ? sanitize(exclusiveSystemCompensationDb)
      : math.max(sanitize(dspHeadroomDb), sanitize(sharedLimiterHeadroomDb));
  // mpv applies a cubic gain curve to its volume control.
  return (volume * 100.0 * math.pow(10.0, -attenuation / 60.0)).clamp(
    0.0,
    100.0,
  );
}
