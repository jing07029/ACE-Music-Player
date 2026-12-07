import 'playback_mode.dart';

class PlaybackPreferences {
  PlaybackPreferences({
    this.lastTrackId,
    double volume = 0.8,
    this.isMuted = false,
    this.mode = PlaybackMode.repeatAll,
  }) : volume = volume.isFinite ? volume.clamp(0.0, 1.0) : 0.8;
  final String? lastTrackId;
  final double volume;
  final bool isMuted;
  final PlaybackMode mode;
}
