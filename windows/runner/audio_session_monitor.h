#ifndef RUNNER_AUDIO_SESSION_MONITOR_H_
#define RUNNER_AUDIO_SESSION_MONITOR_H_
#include <cstdint>
#include <string>
#include <vector>
struct OtherAudioSessionsSnapshot {
  std::vector<int64_t> audible_pids;
  std::vector<int64_t> active_unmuted_pids;
  std::vector<std::string> active_app_names;
};
OtherAudioSessionsSnapshot QueryOtherActiveSessions(const std::string& device_id);
#endif
