import '../../domain/models/audio_signal_path.dart';

abstract interface class AudioPlayerService {
  Stream<Duration> get positionStream;
  Stream<Duration> get durationStream;
  Stream<bool> get playingStream;
  Stream<bool> get completedStream;
  Stream<double> get volumeStream;
  Stream<String> get errorStream;
  Stream<AudioSignalPath> get signalPathStream;
  Stream<List<AudioOutputDevice>> get audioDevicesStream;
  Future<void> setAudioDevice(String deviceId);
  Future<void> open(String filePath, {bool play = true});
  Future<void> play();
  Future<void> pause();
  Future<void> playOrPause();
  Future<void> seek(Duration position);
  Future<void> setVolume(double volume);
  Future<void> setDucked(bool ducked);
  Future<void> setAudioFilter(String filterGraph);
  Future<void> setReplayGain(bool enabled);
  Future<void> setDspHeadroom(double headroomDb);
  Future<void> setSharedOutputTarget({
    int? mixSampleRate,
    double limiterHeadroomDb = 0.0,
  });
  Future<void> setExclusiveAudio(
    bool enabled, {
    bool allowSoftwareVolume = true,
    double systemCompensationDb = 0.0,
    bool systemMuted = false,
    int? sharedMixSampleRate,
  });
  Future<void> setExclusiveSystemCompensation({
    double compensationDb = 0.0,
    bool muted = false,
  });
  Future<void> stop();
  Future<void> dispose();
}
