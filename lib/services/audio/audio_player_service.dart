abstract interface class AudioPlayerService {
  Stream<Duration> get positionStream;
  Stream<Duration> get durationStream;
  Stream<bool> get playingStream;
  Stream<bool> get completedStream;
  Stream<double> get volumeStream;
  Stream<String> get errorStream;
  Future<void> open(String filePath, {bool play = true});
  Future<void> play();
  Future<void> pause();
  Future<void> playOrPause();
  Future<void> seek(Duration position);
  Future<void> setVolume(double volume);
  Future<void> setAudioFilter(String filterGraph);
  Future<void> setReplayGain(bool enabled);
  Future<void> setDspHeadroom(double headroomDb);
  Future<void> setExclusiveAudio(bool enabled);
  Future<void> stop();
  Future<void> dispose();
}
