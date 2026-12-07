const eqBandFrequencies = [60, 230, 910, 3600, 14000];

enum AudioEffectPreset {
  pureDirect('原声直出'),
  stereoStudio('立体声增强'),
  vocalClear('人声清澈'),
  bassBoost('澎湃低音'),
  concertHall('沉浸声场'),
  acgBright('ACG 明亮'),
  lateNight('深夜护耳'),
  custom('自定义');

  const AudioEffectPreset(this.displayName);
  final String displayName;
  String get storageKey => name;
  static AudioEffectPreset fromStorageKey(String? key) =>
      values.firstWhere((p) => p.storageKey == key, orElse: () => pureDirect);
}

double _bounded(double v, double min, double max, double fallback) =>
    v.isFinite ? v.clamp(min, max) : fallback;

class AudioEffectConfig {
  AudioEffectConfig({
    this.enabled = false,
    this.exclusiveAudioMode = false,
    this.preset = AudioEffectPreset.pureDirect,
    double stereoWidth = 1,
    double spatialReverb = 0,
    this.loudnessNormalization = false,
    List<double> eqGains = const [0, 0, 0, 0, 0],
  }) : stereoWidth = _bounded(stereoWidth, 0, 2.5, 1),
       spatialReverb = _bounded(spatialReverb, 0, 1, 0),
       eqGains = List.unmodifiable(
         List.generate(
           5,
           (i) => _bounded(i < eqGains.length ? eqGains[i] : 0, -12, 12, 0),
         ),
       );
  static final defaults = AudioEffectConfig();
  final bool enabled, loudnessNormalization, exclusiveAudioMode;
  final AudioEffectPreset preset;
  final double stereoWidth, spatialReverb;
  final List<double> eqGains;
  factory AudioEffectConfig.forPreset(
    AudioEffectPreset preset, {
    bool exclusiveAudioMode = false,
  }) {
    final (width, reverb, normalize, gains) = switch (preset) {
      AudioEffectPreset.stereoStudio => (
        1.25,
        0.0,
        false,
        [0.0, 0.0, 0.0, 0.0, 0.0],
      ),
      AudioEffectPreset.vocalClear => (
        1.05,
        0.0,
        false,
        [-1.5, -1.0, 1.5, 1.0, 0.0],
      ),
      AudioEffectPreset.bassBoost => (
        1.0,
        0.0,
        false,
        [3.0, 1.5, -1.0, -0.5, 0.0],
      ),
      AudioEffectPreset.concertHall => (
        1.2,
        0.3,
        false,
        [-1.0, 0.0, 0.0, 0.0, -1.0],
      ),
      AudioEffectPreset.acgBright => (
        1.15,
        0.08,
        false,
        [-0.5, -1.0, 1.0, 1.5, 1.0],
      ),
      AudioEffectPreset.lateNight => (
        1.0,
        0.0,
        true,
        [-2.0, -1.0, 1.0, 0.0, -1.0],
      ),
      _ => (1.0, 0.0, false, [0.0, 0.0, 0.0, 0.0, 0.0]),
    };
    return AudioEffectConfig(
      exclusiveAudioMode: exclusiveAudioMode,
      enabled: preset != AudioEffectPreset.pureDirect,
      preset: preset,
      stereoWidth: width,
      spatialReverb: reverb,
      loudnessNormalization: normalize,
      eqGains: gains,
    );
  }
  AudioEffectConfig copyWith({
    bool? enabled,
    bool? exclusiveAudioMode,
    AudioEffectPreset? preset,
    double? stereoWidth,
    double? spatialReverb,
    bool? loudnessNormalization,
    List<double>? eqGains,
  }) => AudioEffectConfig(
    enabled: enabled ?? this.enabled,
    exclusiveAudioMode: exclusiveAudioMode ?? this.exclusiveAudioMode,
    preset:
        preset ??
        ((stereoWidth != null ||
                spatialReverb != null ||
                loudnessNormalization != null ||
                eqGains != null)
            ? AudioEffectPreset.custom
            : this.preset),
    stereoWidth: stereoWidth ?? this.stereoWidth,
    spatialReverb: spatialReverb ?? this.spatialReverb,
    loudnessNormalization: loudnessNormalization ?? this.loudnessNormalization,
    eqGains: eqGains ?? this.eqGains,
  );
  Map<String, dynamic> toJson() => {
    'enabled': enabled,
    'exclusiveAudioMode': exclusiveAudioMode,
    'preset': preset.storageKey,
    'stereoWidth': stereoWidth,
    'spatialReverb': spatialReverb,
    'loudnessNormalization': loudnessNormalization,
    'eqGains': eqGains,
  };
  factory AudioEffectConfig.fromJson(Map<String, dynamic> json) =>
      AudioEffectConfig(
        exclusiveAudioMode: json['exclusiveAudioMode'] == true,
        enabled: json['enabled'] is bool ? json['enabled'] : false,
        preset: AudioEffectPreset.fromStorageKey(
          json['preset'] is String ? json['preset'] : null,
        ),
        stereoWidth:
            (json['stereoWidth'] is num ? json['stereoWidth'] as num : 1)
                .toDouble(),
        spatialReverb:
            (json['spatialReverb'] is num ? json['spatialReverb'] as num : 0)
                .toDouble(),
        loudnessNormalization: json['loudnessNormalization'] == true,
        eqGains: json['eqGains'] is List
            ? (json['eqGains'] as List)
                  .map((v) => v is num ? v.toDouble() : 0.0)
                  .toList()
            : const [0, 0, 0, 0, 0],
      );
  @override
  bool operator ==(Object other) =>
      other is AudioEffectConfig &&
      enabled == other.enabled &&
      exclusiveAudioMode == other.exclusiveAudioMode &&
      preset == other.preset &&
      stereoWidth == other.stereoWidth &&
      spatialReverb == other.spatialReverb &&
      loudnessNormalization == other.loudnessNormalization &&
      List.generate(5, (i) => eqGains[i] == other.eqGains[i]).every((v) => v);
  @override
  int get hashCode => Object.hash(
    enabled,
    exclusiveAudioMode,
    preset,
    stereoWidth,
    spatialReverb,
    loudnessNormalization,
    Object.hashAll(eqGains),
  );
}
