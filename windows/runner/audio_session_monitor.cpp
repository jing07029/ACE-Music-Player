#include "audio_session_monitor.h"
#include <windows.h>
#include <mmdeviceapi.h>
#include <audiopolicy.h>
#include <endpointvolume.h>
#include <wrl/client.h>
#include <set>
using Microsoft::WRL::ComPtr;
namespace {
std::wstring Wide(const std::string& text) {
  const int n = MultiByteToWideChar(CP_UTF8, 0, text.data(), static_cast<int>(text.size()), nullptr, 0);
  std::wstring value(n, L'\0');
  if (n) MultiByteToWideChar(CP_UTF8, 0, text.data(), static_cast<int>(text.size()), value.data(), n);
  return value;
}
std::string ProcessName(DWORD pid) {
  HANDLE process = OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, FALSE, pid);
  if (!process) return {};
  wchar_t path[32768];
  DWORD length = ARRAYSIZE(path);
  const bool ok = QueryFullProcessImageNameW(process, 0, path, &length) != FALSE;
  CloseHandle(process);
  if (!ok) return {};
  std::wstring name(path, length);
  const auto slash = name.find_last_of(L"\\/");
  if (slash != std::wstring::npos) name = name.substr(slash + 1);
  const int n = WideCharToMultiByte(CP_UTF8, 0, name.data(), static_cast<int>(name.size()), nullptr, 0, nullptr, nullptr);
  std::string value(n, '\0');
  if (n) WideCharToMultiByte(CP_UTF8, 0, name.data(), static_cast<int>(name.size()), value.data(), n, nullptr, nullptr);
  return value;
}
}
OtherAudioSessionsSnapshot QueryOtherActiveSessions(const std::string& device_id) {
  OtherAudioSessionsSnapshot snapshot;
  ComPtr<IMMDeviceEnumerator> devices;
  if (FAILED(CoCreateInstance(__uuidof(MMDeviceEnumerator), nullptr, CLSCTX_ALL, IID_PPV_ARGS(&devices)))) return snapshot;
  ComPtr<IMMDevice> device;
  if (device_id.rfind("wasapi/", 0) == 0 && device_id.size() > 7) {
    const auto id = Wide(device_id.substr(7));
    if (FAILED(devices->GetDevice(id.c_str(), &device)) &&
        id.find(L'.') == std::wstring::npos) {
      const auto full_id = L"{0.0.0.00000000}." + id;
      devices->GetDevice(full_id.c_str(), &device);
    }
  }
  if (!device && FAILED(devices->GetDefaultAudioEndpoint(eRender, eConsole, &device))) return snapshot;
  ComPtr<IAudioSessionManager2> manager;
  if (FAILED(device->Activate(__uuidof(IAudioSessionManager2), CLSCTX_ALL, nullptr, reinterpret_cast<void**>(manager.GetAddressOf())))) return snapshot;
  ComPtr<IAudioSessionEnumerator> sessions;
  if (FAILED(manager->GetSessionEnumerator(&sessions))) return snapshot;
  int count = 0;
  if (FAILED(sessions->GetCount(&count))) return snapshot;
  std::set<int64_t> active, audible;
  std::set<std::string> names;
  for (int i = 0; i < count; ++i) {
    ComPtr<IAudioSessionControl> control;
    ComPtr<IAudioSessionControl2> control2;
    if (FAILED(sessions->GetSession(i, &control)) || FAILED(control.As(&control2))) continue;
    DWORD pid = 0;
    AudioSessionState state;
    if (FAILED(control2->GetProcessId(&pid)) || pid == GetCurrentProcessId() ||
        FAILED(control->GetState(&state)) || state != AudioSessionStateActive) continue;
    ComPtr<ISimpleAudioVolume> volume;
    ComPtr<IAudioMeterInformation> meter;
    BOOL muted = TRUE;
    float level = 0, peak = 0;
    if (FAILED(control.As(&volume)) || FAILED(volume->GetMute(&muted)) ||
        FAILED(volume->GetMasterVolume(&level)) || muted || level <= 0.001f ||
        FAILED(control.As(&meter)) || FAILED(meter->GetPeakValue(&peak))) continue;
    if (control2->IsSystemSoundsSession() == S_OK && peak <= 0.0005f) continue;
    active.insert(pid);
    if (peak > 0.0005f) audible.insert(pid);
    const auto name = ProcessName(pid);
    if (!name.empty()) names.insert(name);
  }
  snapshot.audible_pids.assign(audible.begin(), audible.end());
  snapshot.active_unmuted_pids.assign(active.begin(), active.end());
  snapshot.active_app_names.assign(names.begin(), names.end());
  return snapshot;
}
