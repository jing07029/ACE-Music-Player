#ifndef RUNNER_AUDIO_SESSION_MONITOR_H_
#define RUNNER_AUDIO_SESSION_MONITOR_H_
#include <string>

struct EndpointVolumeInfo {
  bool available = false;
  bool has_hardware_volume = false;
  bool muted = false;
  double scalar = 1.0;
  double level_db = 0.0;
  int mix_sample_rate = 0;
  int mix_channels = 0;
  int mix_bits_per_sample = 0;
  bool mix_is_float = false;
};

EndpointVolumeInfo QueryEndpointVolume(const std::string& device_id);

#endif  // RUNNER_AUDIO_SESSION_MONITOR_H_
