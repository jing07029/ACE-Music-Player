import '../../domain/models/audio_effect_config.dart';

/// Uses only filters bundled by media_kit_libs_audio. Soundstage controls are
/// gentle tonal approximations, rather than unsupported stereo/reverb effects.
String buildMpvAudioFilterGraph(AudioEffectConfig config) {
  if (!config.enabled) return '';
  final gains = _effectiveGains(config);
  final mono = config.stereoWidth < 0.15;
  final filters = <String>[
    for (final entry in gains.entries)
      if (entry.value.abs() >= 0.1)
        'equalizer=f=${entry.key}:t=q:w=1.41:g=${entry.value.clamp(-12.0, 12.0).toStringAsFixed(1)}',
  ];
  if (filters.isEmpty && !mono) return '';
  // A neutral EQ keeps even the mono-only chain in the supported lavfi form.
  if (filters.isEmpty) filters.add('equalizer=f=60:t=q:w=1.41:g=0.0');
  return 'format=format=doublep${mono ? ':channels=mono' : ''},lavfi=[${filters.join(',')}]';
}

Map<int, double> _effectiveGains(AudioEffectConfig config) {
  final gains = <int, double>{
    for (var i = 0; i < eqBandFrequencies.length; i++)
      eqBandFrequencies[i]: config.eqGains[i],
  };
  if (config.stereoWidth > 1.02) {
    final amount = (config.stereoWidth - 1) / 1.5;
    gains[3200] = amount * 1.2;
    gains[10000] = amount * 1.8;
  }
  if (config.spatialReverb >= 0.02) {
    gains[160] = config.spatialReverb * 1.2;
    gains[6500] = config.spatialReverb * 0.8;
  }
  return {
    for (final e in gains.entries)
      if (e.value.abs() >= 0.1)
        e.key: double.parse(e.value.clamp(-12.0, 12.0).toStringAsFixed(1)),
  };
}

/// Conservative overlap estimate with 1 dB inter-sample peak protection.
double computeDspHeadroomDb(AudioEffectConfig config) {
  if (!config.enabled) return 0;
  final positive = _effectiveGains(config).values.where((g) => g > 0).toList()
    ..sort((a, b) => b.compareTo(a));
  if (positive.isEmpty) return 0;
  return (positive.first + (positive.length > 1 ? positive[1] * 0.35 : 0) + 1)
      .clamp(0.0, 14.0);
}
