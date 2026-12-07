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
  sharedMixer('经过系统共享混音器（非独占无损）'),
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
    this.smartExclusiveHint,
    this.verdict = AudioSignalVerdict.idle,
    this.detail = '等待音频输出',
  });
  final String? smartExclusiveHint;
  final AudioFormatSnapshot source, output;
  final String driver, deviceName, detail;
  final bool exclusiveActive, dspActive, replayGainActive, softwareVolumeActive;
  final AudioSignalVerdict verdict;
  AudioSignalPath withSmartExclusiveHint(String? hint) => AudioSignalPath(
    source: source,
    output: output,
    driver: driver,
    deviceName: deviceName,
    exclusiveActive: exclusiveActive,
    dspActive: dspActive,
    replayGainActive: replayGainActive,
    softwareVolumeActive: softwareVolumeActive,
    verdict: verdict,
    detail: detail,
    smartExclusiveHint: hint,
  );
  factory AudioSignalPath.evaluate({
    required AudioFormatSnapshot source,
    required AudioFormatSnapshot output,
    String driver = '',
    String deviceName = 'auto',
    bool exclusiveActive = false,
    bool dspActive = false,
    bool replayGainActive = false,
    bool softwareVolumeActive = false,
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
    final verdict = mobile && !dspActive && !exclusive
        ? AudioSignalVerdict.mobileDirect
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
      detail:
          '${source.displayText} → $driver / $deviceName / ${output.displayText}${changes.isEmpty ? '' : ' · ${changes.join(' / ')}'}'
          '${verdict == AudioSignalVerdict.exclusiveSoftwareVolume ? ' · 应用音量 100% 且无需系统衰减时可逐位直通' : ''}',
    );
  }
}
