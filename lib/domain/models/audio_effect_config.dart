enum AudioExclusiveMode {
  off('共享混音模式'),
  autoWhenSolo('智能自动独占（仅本软件发声时无损直通）'),
  always('始终强制 WASAPI 独占');

  const AudioExclusiveMode(this.displayName);
  final String displayName;
}

const eqBandFrequencies = [
  31,
  62,
  125,
  250,
  500,
  1000,
  2000,
  4000,
  8000,
  16000,
];
const eqBandLabels = [
  '31Hz',
  '62Hz',
  '125Hz',
  '250Hz',
  '500Hz',
  '1kHz',
  '2kHz',
  '4kHz',
  '8kHz',
  '16kHz',
];

enum AudioEffectPreset {
  pureDirect('原声直出'),
  stereoStudio('清晰监听'),
  vocalClear('人声清澈'),
  bassBoost('澎湃低音'),
  concertHall('音乐厅'),
  acgBright('ACG 华丽高频'),
  lateNight('深夜护耳'),
  lofi('复古 Lo-Fi'),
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
    bool exclusiveAudioMode = false,
    AudioExclusiveMode? exclusiveMode,
    this.audioDeviceId = 'auto',
    this.exclusiveSoftwareVolume = true,
    this.preset = AudioEffectPreset.pureDirect,
    double stereoWidth = 1,
    double spatialReverb = 0,
    this.loudnessNormalization = false,
    List<double> eqGains = const [0, 0, 0, 0, 0, 0, 0, 0, 0, 0],
  }) : exclusiveMode =
           exclusiveMode ??
           (exclusiveAudioMode
               ? AudioExclusiveMode.always
               : AudioExclusiveMode.off),
       stereoWidth = _bounded(stereoWidth, 0, 2.5, 1),
       spatialReverb = _bounded(spatialReverb, 0, 1, 0),
       eqGains = List.unmodifiable(
         List.generate(
           10,
           (i) => _bounded(i < eqGains.length ? eqGains[i] : 0, -12, 12, 0),
         ),
       );
  static final defaults = AudioEffectConfig();
  final bool enabled, loudnessNormalization, exclusiveSoftwareVolume;
  final AudioExclusiveMode exclusiveMode;
  bool get exclusiveAudioMode => exclusiveMode != AudioExclusiveMode.off;
  final String audioDeviceId;
  final AudioEffectPreset preset;
  final double stereoWidth, spatialReverb;
  final List<double> eqGains;
  factory AudioEffectConfig.forPreset(
    AudioEffectPreset preset, {
    bool exclusiveAudioMode = false,
  }) {
    final List<double> gains = switch (preset) {
      AudioEffectPreset.bassBoost => [6, 5, 3, 1, 0, -1, -1, 0, 1, 2],
      AudioEffectPreset.vocalClear => [-2, -1, 0, 2, 4, 4, 3, 1, 0, -1],
      AudioEffectPreset.concertHall => [2, 2, 1, 0, -1, -1, 1, 2, 2, 1],
      AudioEffectPreset.acgBright => [1, 1, 0, -1, 0, 1, 2, 3.5, 4, 3],
      AudioEffectPreset.stereoStudio => [1, 0, -1, -1, 0, 1, 2, 2.5, 3, 2],
      AudioEffectPreset.lofi => [-4, -2, 0, 2, 3, 2, 0, -3, -7, -10],
      AudioEffectPreset.lateNight => [-4, -2, 0, 1, 2, 1, 0, -1, -3, -4],
      _ => List.filled(10, 0),
    };
    return AudioEffectConfig(
      exclusiveAudioMode: exclusiveAudioMode,
      enabled: preset != AudioEffectPreset.pureDirect,
      preset: preset,
      loudnessNormalization: preset == AudioEffectPreset.lateNight,
      eqGains: gains,
    );
  }
  AudioEffectConfig copyWith({
    bool? enabled,
    bool? exclusiveAudioMode,
    AudioExclusiveMode? exclusiveMode,
    String? audioDeviceId,
    bool? exclusiveSoftwareVolume,
    AudioEffectPreset? preset,
    double? stereoWidth,
    double? spatialReverb,
    bool? loudnessNormalization,
    List<double>? eqGains,
  }) => AudioEffectConfig(
    audioDeviceId: audioDeviceId ?? this.audioDeviceId,
    exclusiveSoftwareVolume:
        exclusiveSoftwareVolume ?? this.exclusiveSoftwareVolume,
    enabled: enabled ?? this.enabled,
    exclusiveMode:
        exclusiveMode ??
        (exclusiveAudioMode == null
            ? this.exclusiveMode
            : (exclusiveAudioMode
                  ? AudioExclusiveMode.always
                  : AudioExclusiveMode.off)),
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
    'audioDeviceId': audioDeviceId,
    'exclusiveSoftwareVolume': exclusiveSoftwareVolume,
    'exclusiveVolumeSchema': 2,
    'enabled': enabled,
    'exclusiveAudioMode': exclusiveAudioMode,
    'exclusiveMode': exclusiveMode.name,
    'preset': preset.storageKey,
    'stereoWidth': stereoWidth,
    'spatialReverb': spatialReverb,
    'loudnessNormalization': loudnessNormalization,
    'eqGains': eqGains,
  };
  factory AudioEffectConfig.fromJson(Map<String, dynamic> json) =>
      AudioEffectConfig(
        audioDeviceId:
            json['audioDeviceId'] is String &&
                (json['audioDeviceId'] as String).trim().isNotEmpty
            ? json['audioDeviceId']
            : 'auto',
        exclusiveSoftwareVolume: switch (json['exclusiveVolumeSchema']) {
          final num version when version >= 2 =>
            json['exclusiveSoftwareVolume'] == true,
          _ => true,
        },
        exclusiveMode: json.containsKey('exclusiveMode')
            ? AudioExclusiveMode.values.firstWhere(
                (m) => m.name == json['exclusiveMode'],
                orElse: () => AudioExclusiveMode.off,
              )
            : (json['exclusiveAudioMode'] == true
                  ? AudioExclusiveMode.always
                  : AudioExclusiveMode.off),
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
            ? (json['eqGains'] as List).length == 5
                  ? (json['eqGains'] as List)
                        .expand(
                          (v) => [
                            v is num ? v.toDouble() : 0.0,
                            v is num ? v.toDouble() : 0.0,
                          ],
                        )
                        .toList()
                  : (json['eqGains'] as List)
                        .map((v) => v is num ? v.toDouble() : 0.0)
                        .toList()
            : const [0, 0, 0, 0, 0, 0, 0, 0, 0, 0],
      );
  @override
  bool operator ==(Object other) =>
      other is AudioEffectConfig &&
      audioDeviceId == other.audioDeviceId &&
      exclusiveSoftwareVolume == other.exclusiveSoftwareVolume &&
      enabled == other.enabled &&
      exclusiveMode == other.exclusiveMode &&
      preset == other.preset &&
      stereoWidth == other.stereoWidth &&
      spatialReverb == other.spatialReverb &&
      loudnessNormalization == other.loudnessNormalization &&
      List.generate(10, (i) => eqGains[i] == other.eqGains[i]).every((v) => v);
  @override
  int get hashCode => Object.hash(
    enabled,
    exclusiveMode,
    preset,
    stereoWidth,
    spatialReverb,
    loudnessNormalization,
    audioDeviceId,
    exclusiveSoftwareVolume,
    Object.hashAll(eqGains),
  );
}
