import '../../domain/models/audio_effect_config.dart';

String buildMpvAudioFilterGraph(
  AudioEffectConfig config, {
  bool? exclusiveActive,
}) {
  if ((exclusiveActive ?? config.exclusiveAudioMode) || !config.enabled) {
    return '';
  }
  final filters = <String>[
    for (var i = 0; i < eqBandFrequencies.length; i++)
      if (config.eqGains[i].abs() >= 0.1)
        'equalizer=f=${eqBandFrequencies[i]}:t=o:w=1.0:g=${config.eqGains[i].toStringAsFixed(1)}',
  ];
  return filters.isEmpty
      ? ''
      : 'format=format=doublep,lavfi=[${filters.join(',')}]';
}

double computeDspHeadroomDb(AudioEffectConfig config, {bool? exclusiveActive}) {
  if ((exclusiveActive ?? config.exclusiveAudioMode) || !config.enabled) {
    return 0;
  }
  final maxPositive = config.eqGains.fold<double>(0, (a, b) => a > b ? a : b);
  return maxPositive <= 0 ? 0 : (maxPositive * 0.65 + 0.5).clamp(0.0, 8.0);
}
