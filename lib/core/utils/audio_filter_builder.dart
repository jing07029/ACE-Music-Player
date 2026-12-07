import '../../domain/models/audio_effect_config.dart';

/// Uses only filters bundled by media_kit_libs_audio. Soundstage controls are
/// gentle tonal approximations, rather than unsupported stereo/reverb effects.
String buildMpvAudioFilterGraph(AudioEffectConfig config) {
  if (!config.enabled) return '';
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
  final mono = config.stereoWidth < 0.15;
  final filters = <String>[
    for (final entry in gains.entries)
      if (entry.value.abs() >= 0.1)
        'equalizer=f=${entry.key}:t=q:w=1.41:g=${entry.value.clamp(-12.0, 12.0).toStringAsFixed(1)}',
  ];
  if (filters.isEmpty && !mono) return '';
  // A neutral EQ keeps even the mono-only chain in the supported lavfi form.
  if (filters.isEmpty) filters.add('equalizer=f=60:t=q:w=1.41:g=0.0');
  return 'format=format=floatp${mono ? ':channels=mono' : ''},lavfi=[${filters.join(',')}]';
}
