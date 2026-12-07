#ifndef RUNNER_AUDIO_SESSION_MONITOR_H_
#define RUNNER_AUDIO_SESSION_MONITOR_H_
#include <windows.h>
#include <cstdint>
#include <optional>
#include <string>
#include <vector>
struct OtherAudioSessionsSnapshot {
  std::vector<int64_t> audible_pids;
  std::vector<int64_t> active_unmuted_pids;
  std::vector<std::string> active_app_names;
  std::vector<int64_t> all_session_pids;
  std::vector<std::string> smtc_playing_apps;
};
OtherAudioSessionsSnapshot QueryOtherActiveSessions(const std::string& device_id);
constexpr UINT kSmtcTimeoutMs = 200;
uint64_t RequestSmtcSnapshot(HWND hwnd, UINT ready_message);
std::optional<std::vector<std::string>> ReadSmtcSnapshot(uint64_t generation,
                                                        bool allow_cached);
#endif
