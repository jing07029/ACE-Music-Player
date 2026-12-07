#include "audio_session_monitor.h"
#include <mmdeviceapi.h>
#include <audiopolicy.h>
#include <endpointvolume.h>
#include <wrl/client.h>
#include <winrt/Windows.Foundation.Collections.h>
#include <winrt/Windows.Media.Control.h>

#include <algorithm>
#include <chrono>
#include <condition_variable>
#include <cwctype>
#include <memory>
#include <mutex>
#include <set>
#include <thread>

using Microsoft::WRL::ComPtr;
namespace {
using namespace winrt::Windows::Media::Control;
using SmtcManager = GlobalSystemMediaTransportControlsSessionManager;

std::vector<std::string> ReadSmtcApps(SmtcManager& manager) {
  if (!manager) {
    auto request = SmtcManager::RequestAsync();
    if (request.wait_for(std::chrono::milliseconds(kSmtcTimeoutMs)) ==
        winrt::Windows::Foundation::AsyncStatus::Started) {
      request.Cancel();
      return {};
    }
    manager = request.get();
  }
  if (!manager) return {};

  std::set<std::string> apps;
  for (const auto& session : manager.GetSessions()) {
    try {
      const auto info = session.GetPlaybackInfo();
      if (!info || info.PlaybackStatus() !=
                       GlobalSystemMediaTransportControlsSessionPlaybackStatus::Playing) {
        continue;
      }
      std::wstring id(session.SourceAppUserModelId());
      std::transform(id.begin(), id.end(), id.begin(),
                     [](wchar_t ch) { return static_cast<wchar_t>(std::towlower(ch)); });
      if (id.empty() || id.find(L"ace_music_player") != std::wstring::npos) continue;
      const auto slash = id.find_last_of(L"\\/");
      if (slash != std::wstring::npos) id.erase(0, slash + 1);
      // Packaged apps identify the package family before the entry point.
      const auto entry = id.find(L'!');
      if (entry != std::wstring::npos) {
        id.resize(entry);
        const auto publisher = id.rfind(L'_');
        if (publisher != std::wstring::npos) id.resize(publisher);
      }
      if (id == L"chrome" || id == L"msedge" || id == L"firefox") id += L".exe";
      if (!id.empty()) apps.insert(winrt::to_string(std::wstring_view(id)));
    } catch (...) {
      // A session can disappear between enumeration and inspection.
    }
  }
  return {apps.begin(), apps.end()};
}

struct SmtcWorker {
  std::mutex mutex;
  std::condition_variable changed;
  uint64_t requested = 0;
  uint64_t completed = 0;
  bool unavailable = false;
  HWND notify_window = nullptr;
  UINT ready_message = 0;
  std::vector<std::string> playing_apps;

  void Run() {
    try {
      winrt::init_apartment(winrt::apartment_type::multi_threaded);
    } catch (...) {
      std::lock_guard lock(mutex);
      unavailable = true;
      if (notify_window) PostMessage(notify_window, ready_message, 0, 0);
      return;
    }
    SmtcManager manager{nullptr};
    for (;;) {
      std::unique_lock lock(mutex);
      changed.wait(lock, [this] { return completed < requested; });
      const auto generation = requested;
      const auto hwnd = notify_window;
      const auto message = ready_message;
      lock.unlock();

      std::vector<std::string> apps;
      try {
        apps = ReadSmtcApps(manager);
      } catch (...) {
        manager = nullptr;
      }

      lock.lock();
      playing_apps = std::move(apps);
      completed = generation;
      lock.unlock();
      PostMessage(hwnd, message, 0, 0);
    }
  }
};

SmtcWorker& GetSmtcWorker() {
  // The worker owns its MTA apartment for the life of the process.
  static const auto worker = [] {
    auto state = std::make_shared<SmtcWorker>();
    std::thread([state] { state->Run(); }).detach();
    return state;
  }();
  return *worker;
}

std::wstring Wide(const std::string& text) {
  const int n = MultiByteToWideChar(CP_UTF8, 0, text.data(), static_cast<int>(text.size()), nullptr, 0);
  std::wstring value(n, L'\0');
  if (n) MultiByteToWideChar(CP_UTF8, 0, text.data(), static_cast<int>(text.size()), value.data(), n);
  return value;
}

ComPtr<IMMDevice> ResolveRenderDevice(IMMDeviceEnumerator* enumerator,
                                      const std::string& device_id) {
  ComPtr<IMMDevice> device;
  const auto id = Wide(device_id.rfind("wasapi/", 0) == 0
                           ? device_id.substr(7)
                           : device_id);
  if (!id.empty() && id != L"auto") {
    if (FAILED(enumerator->GetDevice(id.c_str(), &device)) &&
        id.front() == L'{' && id.find(L'.') == std::wstring::npos) {
      const auto full_id = L"{0.0.0.00000000}." + id;
      enumerator->GetDevice(full_id.c_str(), &device);
    }
  }
  if (!device) enumerator->GetDefaultAudioEndpoint(eRender, eConsole, &device);
  return device;
}

EndpointVolumeInfo ReadEndpointVolume(IMMDevice* device) {
  if (!device) return {};
  ComPtr<IAudioEndpointVolume> volume;
  if (FAILED(device->Activate(__uuidof(IAudioEndpointVolume), CLSCTX_ALL,
                              nullptr, reinterpret_cast<void**>(
                                           volume.GetAddressOf())))) {
    return {};
  }
  DWORD hardware_support = 0;
  BOOL muted = FALSE;
  float scalar = 1.0f;
  float level_db = 0.0f;
  if (FAILED(volume->QueryHardwareSupport(&hardware_support)) ||
      FAILED(volume->GetMute(&muted)) ||
      FAILED(volume->GetMasterVolumeLevelScalar(&scalar)) ||
      FAILED(volume->GetMasterVolumeLevel(&level_db))) {
    return {};
  }
  return {true, (hardware_support & ENDPOINT_HARDWARE_SUPPORT_VOLUME) != 0,
          muted != FALSE, scalar, level_db};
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
uint64_t RequestSmtcSnapshot(HWND hwnd, UINT ready_message) {
  try {
    auto& worker = GetSmtcWorker();
    std::lock_guard lock(worker.mutex);
    if (worker.unavailable) return 0;
    worker.notify_window = hwnd;
    worker.ready_message = ready_message;
    worker.changed.notify_one();
    return ++worker.requested;
  } catch (...) {
    return 0;
  }
}

std::optional<std::vector<std::string>> ReadSmtcSnapshot(uint64_t generation,
                                                        bool allow_cached) {
  if (generation == 0) return std::vector<std::string>{};
  auto& worker = GetSmtcWorker();
  std::lock_guard lock(worker.mutex);
  if (allow_cached || worker.unavailable || worker.completed >= generation) {
    return worker.playing_apps;
  }
  return std::nullopt;
}

EndpointVolumeInfo QueryEndpointVolume(const std::string& device_id) {
  ComPtr<IMMDeviceEnumerator> devices;
  if (FAILED(CoCreateInstance(__uuidof(MMDeviceEnumerator), nullptr,
                              CLSCTX_ALL, IID_PPV_ARGS(&devices)))) {
    return {};
  }
  const auto device = ResolveRenderDevice(devices.Get(), device_id);
  return ReadEndpointVolume(device.Get());
}

OtherAudioSessionsSnapshot QueryOtherActiveSessions(const std::string& device_id) {
  OtherAudioSessionsSnapshot snapshot;
  ComPtr<IMMDeviceEnumerator> devices;
  if (FAILED(CoCreateInstance(__uuidof(MMDeviceEnumerator), nullptr, CLSCTX_ALL, IID_PPV_ARGS(&devices)))) return snapshot;
  const auto device = ResolveRenderDevice(devices.Get(), device_id);
  if (!device) return snapshot;
  snapshot.endpoint_volume = ReadEndpointVolume(device.Get());
  ComPtr<IAudioSessionManager2> manager;
  if (FAILED(device->Activate(__uuidof(IAudioSessionManager2), CLSCTX_ALL, nullptr, reinterpret_cast<void**>(manager.GetAddressOf())))) return snapshot;
  ComPtr<IAudioSessionEnumerator> sessions;
  if (FAILED(manager->GetSessionEnumerator(&sessions))) return snapshot;
  int count = 0;
  if (FAILED(sessions->GetCount(&count))) return snapshot;
  std::set<int64_t> active, audible, all;
  std::set<std::string> names;
  for (int i = 0; i < count; ++i) {
    ComPtr<IAudioSessionControl> control;
    ComPtr<IAudioSessionControl2> control2;
    if (FAILED(sessions->GetSession(i, &control)) || FAILED(control.As(&control2))) continue;
    DWORD pid = 0;
    AudioSessionState state;
    if (FAILED(control2->GetProcessId(&pid)) || pid == GetCurrentProcessId() ||
        FAILED(control->GetState(&state)) ||
        (state != AudioSessionStateActive && state != AudioSessionStateInactive)) continue;
    ComPtr<ISimpleAudioVolume> volume;
    ComPtr<IAudioMeterInformation> meter;
    BOOL muted = TRUE;
    float level = 0, peak = 0;
    if (FAILED(control.As(&volume)) || FAILED(volume->GetMute(&muted)) || muted) continue;
    all.insert(pid);
    if (state != AudioSessionStateActive ||
        FAILED(volume->GetMasterVolume(&level)) || level <= 0.001f) continue;
    if (SUCCEEDED(control.As(&meter))) meter->GetPeakValue(&peak);
    if (control2->IsSystemSoundsSession() == S_OK && peak <= 0.0005f) continue;
    active.insert(pid);
    if (peak > 0.0005f) audible.insert(pid);
    const auto name = ProcessName(pid);
    if (!name.empty()) names.insert(name);
  }
  snapshot.audible_pids.assign(audible.begin(), audible.end());
  snapshot.active_unmuted_pids.assign(active.begin(), active.end());
  snapshot.active_app_names.assign(names.begin(), names.end());
  snapshot.all_session_pids.assign(all.begin(), all.end());
  return snapshot;
}
