class EndpointVolumeSnapshot {
  const EndpointVolumeSnapshot({
    this.available = false,
    this.hasHardwareVolume = false,
    this.muted = false,
    this.scalar = 1.0,
    this.levelDb = 0.0,
    this.mixSampleRate = 0,
    this.mixChannels = 0,
    this.mixBitsPerSample = 0,
    this.mixIsFloat = false,
  });

  final bool available, hasHardwareVolume, muted;
  final double scalar, levelDb;
  final int mixSampleRate, mixChannels, mixBitsPerSample;
  final bool mixIsFloat;

  bool get hasValidMixSampleRate =>
      mixSampleRate >= 8000 && mixSampleRate <= 384000;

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
