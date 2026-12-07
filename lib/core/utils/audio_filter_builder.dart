import '../../domain/models/audio_effect_config.dart';

String buildMpvAudioFilterGraph(AudioEffectConfig config) {
  if (!config.enabled) return '';
  final filters = <String>[];
  if ((config.stereoWidth - 1).abs() >= 0.02) {
    filters.add('extrastereo=m=${config.stereoWidth.toStringAsFixed(2)}');
  }
  for (var i = 0; i < eqBandFrequencies.length; i++) {
    final gain = config.eqGains[i];
    if (gain.abs() >= 0.1) {
      filters.add(
        'equalizer=f=${eqBandFrequencies[i]}:t=q:w=1.41:g=${gain.toStringAsFixed(1)}',
      );
    }
  }
  final r = config.spatialReverb;
  if (r >= 0.02) {
    final d1 = 22 + (r * 30).round(), d2 = 44 + (r * 46).round();
    final k1 = (0.08 + r * 0.22).toStringAsFixed(2),
        k2 = (0.04 + r * 0.12).toStringAsFixed(2);
    filters.add('aecho=0.88:0.86:$d1|$d2:$k1|$k2');
  }
  if (config.loudnessNormalization) filters.add('dynaudnorm=f=150:g=15:p=0.90');
  return filters.isEmpty ? '' : 'lavfi=[${filters.join(',')}]';
}
