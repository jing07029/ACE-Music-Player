import 'dart:math' as math;

double computeEffectiveMpvVolume({
  required double userVolume,
  required bool exclusive,
  required bool allowSoftwareVolume,
  required double dspHeadroomDb,
  double exclusiveSystemCompensationDb = 0.0,
  bool exclusiveSystemMuted = false,
}) {
  final volume = userVolume.isFinite ? userVolume.clamp(0.0, 1.0) : 0.8;
  if (volume == 0) return 0.0;
  if (exclusive && !allowSoftwareVolume) return 100.0;
  if (exclusive && exclusiveSystemMuted) return 0.0;

  final db = exclusive ? exclusiveSystemCompensationDb : dspHeadroomDb;
  final attenuation = db.isFinite ? db.clamp(0.0, 60.0) : 0.0;
  return (volume * 100.0 * math.pow(10.0, -attenuation / 60.0)).clamp(
    0.0,
    100.0,
  );
}
