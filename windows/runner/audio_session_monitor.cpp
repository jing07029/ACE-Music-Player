#include "audio_session_monitor.h"

#include <windows.h>
#include <audioclient.h>
#include <endpointvolume.h>
#include <ksmedia.h>
#include <mmdeviceapi.h>
#include <wrl/client.h>

using Microsoft::WRL::ComPtr;

namespace {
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
  EndpointVolumeInfo info;
  if (!device) return info;

  ComPtr<IAudioEndpointVolume> volume;
  DWORD hardware_support = 0;
  BOOL muted = FALSE;
  float scalar = 1.0f;
  float level_db = 0.0f;
  if (SUCCEEDED(device->Activate(__uuidof(IAudioEndpointVolume), CLSCTX_ALL,
                                 nullptr, &volume)) &&
      SUCCEEDED(volume->QueryHardwareSupport(&hardware_support)) &&
      SUCCEEDED(volume->GetMute(&muted)) &&
      SUCCEEDED(volume->GetMasterVolumeLevelScalar(&scalar)) &&
      SUCCEEDED(volume->GetMasterVolumeLevel(&level_db))) {
    info.available = true;
    info.has_hardware_volume =
        (hardware_support & ENDPOINT_HARDWARE_SUPPORT_VOLUME) != 0;
    info.muted = muted != FALSE;
    info.scalar = scalar;
    info.level_db = level_db;
  }

  ComPtr<IAudioClient> client;
  WAVEFORMATEX* mix = nullptr;
  if (SUCCEEDED(device->Activate(__uuidof(IAudioClient), CLSCTX_ALL,
                                 nullptr, &client)) &&
      SUCCEEDED(client->GetMixFormat(&mix)) && mix) {
    info.mix_sample_rate = static_cast<int>(mix->nSamplesPerSec);
    info.mix_channels = mix->nChannels;
    info.mix_bits_per_sample = mix->wBitsPerSample;
    info.mix_is_float = mix->wFormatTag == WAVE_FORMAT_IEEE_FLOAT ||
        (mix->wFormatTag == WAVE_FORMAT_EXTENSIBLE &&
         mix->cbSize >= sizeof(WAVEFORMATEXTENSIBLE) - sizeof(WAVEFORMATEX) &&
         IsEqualGUID(reinterpret_cast<const WAVEFORMATEXTENSIBLE*>(mix)->SubFormat,
                     KSDATAFORMAT_SUBTYPE_IEEE_FLOAT));
  }
  CoTaskMemFree(mix);
  return info;
}
}  // namespace

EndpointVolumeInfo QueryEndpointVolume(const std::string& device_id) {
  ComPtr<IMMDeviceEnumerator> devices;
  if (FAILED(CoCreateInstance(__uuidof(MMDeviceEnumerator), nullptr,
                              CLSCTX_ALL, IID_PPV_ARGS(&devices)))) {
    return {};
  }
  const auto device = ResolveRenderDevice(devices.Get(), device_id);
  return ReadEndpointVolume(device.Get());
}
