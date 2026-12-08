class AudioOutputDevice {
  const AudioOutputDevice({required this.name, required this.description});
  static const auto = AudioOutputDevice(
    name: 'auto',
    description: '自动选择系统默认设备',
  );
  final String name, description;
}

class AudioFormatSnapshot {
  const AudioFormatSnapshot({
    this.sampleRate,
    this.channels,
    this.channelCount,
    this.format,
  });
  final int? sampleRate, channelCount;
  final String? channels, format;
  String get displayText => [
    if (sampleRate != null) '${sampleRate! / 1000} kHz',
    ?format,
    if (channels != null)
      channels!
    else if (channelCount != null)
      '$channelCount ch',
  ].join(' / ');
}

enum AudioSignalVerdict {
  idle('待机'),
  bitPerfect('Bit-Perfect 原生逐位无损'),
  exclusiveResampled('WASAPI 独占（设备采样率适配）'),
  mobileDirect('Android 本地无损输出'),
  sharedMixer('系统共享混音模式'),
  highPrecisionShared('高精共享无损（匹配系统混音）'),
  dspProcessed('10 段均衡器调音处理中'),
  exclusiveSoftwareVolume('WASAPI 独占无损（软件音量调节中）');

  const AudioSignalVerdict(this.displayName);
  final String displayName;
}

class AudioSignalPath {
  const AudioSignalPath({
    this.source = const AudioFormatSnapshot(),
    this.output = const AudioFormatSnapshot(),
    this.driver = '',
    this.deviceName = 'auto',
    this.exclusiveActive = false,
    this.dspActive = false,
    this.replayGainActive = false,
    this.softwareVolumeActive = false,
    this.sharedMixSampleRate,
    this.sharedLimiterHeadroomDb = 0,
    this.verdict = AudioSignalVerdict.idle,
    this.detail = '等待音频输出',
  });
  final int? sharedMixSampleRate;
  final double sharedLimiterHeadroomDb;
  final AudioFormatSnapshot source, output;
  final String driver, deviceName, detail;
  final bool exclusiveActive, dspActive, replayGainActive, softwareVolumeActive;
  final AudioSignalVerdict verdict;
  factory AudioSignalPath.evaluate({
    required AudioFormatSnapshot source,
    required AudioFormatSnapshot output,
    String driver = '',
    String deviceName = 'auto',
    bool exclusiveActive = false,
    bool dspActive = false,
    bool replayGainActive = false,
    bool softwareVolumeActive = false,
    int? sharedMixSampleRate,
    double sharedLimiterHeadroomDb = 0,
  }) {
    // A requested exclusive mode alone is insufficient: WASAPI must be active.
    final backend = driver.toLowerCase();
    final exclusive = exclusiveActive && backend == 'wasapi';
    final mobile = const {'audiotrack', 'opensles', 'aaudio'}.contains(backend);
    final ready =
        source.sampleRate != null &&
        output.sampleRate != null &&
        driver.isNotEmpty;
    final perfect =
        exclusive &&
        !dspActive &&
        !replayGainActive &&
        !softwareVolumeActive &&
        source.sampleRate != null &&
        output.sampleRate == source.sampleRate;
    final highPrecisionShared =
        backend == 'wasapi' &&
        !exclusive &&
        !dspActive &&
        sharedMixSampleRate != null &&
        sharedMixSampleRate > 0 &&
        output.sampleRate == sharedMixSampleRate;
    final verdict = mobile && !dspActive && !exclusive
        ? AudioSignalVerdict.mobileDirect
        : highPrecisionShared
        ? AudioSignalVerdict.highPrecisionShared
        : !ready
        ? AudioSignalVerdict.idle
        : dspActive || (exclusive && replayGainActive)
        ? AudioSignalVerdict.dspProcessed
        : !exclusive
        ? AudioSignalVerdict.sharedMixer
        : perfect
        ? AudioSignalVerdict.bitPerfect
        : source.sampleRate != output.sampleRate
        ? AudioSignalVerdict.exclusiveResampled
        : AudioSignalVerdict.exclusiveSoftwareVolume;
    final changes = [
      if (dspActive) 'EQ',
      if (replayGainActive) 'ReplayGain',
      if (softwareVolumeActive) '软件音量',
    ];
    final sharedDetails = verdict == AudioSignalVerdict.highPrecisionShared
        ? [
            '128-tap 匹配系统 ${sharedMixSampleRate! / 1000} kHz',
            if (sharedLimiterHeadroomDb > 0)
              '-${sharedLimiterHeadroomDb.toStringAsFixed(1)} dB 防限幅',
          ]
        : const <String>[];
    return AudioSignalPath(
      source: source,
      output: output,
      driver: driver,
      deviceName: deviceName,
      exclusiveActive: exclusive,
      dspActive: dspActive,
      replayGainActive: replayGainActive,
      softwareVolumeActive: softwareVolumeActive,
      verdict: verdict,
      sharedMixSampleRate: sharedMixSampleRate,
      sharedLimiterHeadroomDb: sharedLimiterHeadroomDb,
      detail:
          '${source.displayText} → $driver / $deviceName / ${output.displayText}${changes.isEmpty ? '' : ' · ${changes.join(' / ')}'}'
          '${sharedDetails.isEmpty ? '' : ' · ${sharedDetails.join(' · ')}'}'
          '${verdict == AudioSignalVerdict.exclusiveSoftwareVolume ? ' · 应用音量 100% 且无需系统衰减时可逐位直通' : ''}',
    );
  }
}
