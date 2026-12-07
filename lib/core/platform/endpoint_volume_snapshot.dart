class EndpointVolumeSnapshot {
  const EndpointVolumeSnapshot({
    this.available = false,
    this.hasHardwareVolume = false,
    this.muted = false,
    this.scalar = 1.0,
    this.levelDb = 0.0,
  });

  final bool available, hasHardwareVolume, muted;
  final double scalar, levelDb;

  double get exclusiveCompensationDb =>
      available &&
          !hasHardwareVolume &&
          !muted &&
          levelDb.isFinite &&
          levelDb < 0
      ? (-levelDb).clamp(0.0, 60.0)
      : 0.0;

  bool get exclusiveSystemMuted => available && !hasHardwareVolume && muted;
}
