#include "flutter_window.h"

#include <algorithm>
#include <dwmapi.h>
#include <optional>
#include <shellapi.h>
#include "resource.h"
namespace {
constexpr UINT kTrayMessage = WM_APP + 101;
constexpr UINT kSmtcReadyMessage = WM_APP + 102;
constexpr UINT_PTR kQuitTimer = 101;
constexpr UINT_PTR kSmtcTimer = 102;
constexpr DWORD kDefaultCorners = 0;
constexpr DWORD kRoundedCorners = 2;
constexpr DWORD kCornerPreference = 33;

MONITORINFO MonitorInfoForWindow(HWND hwnd) {
  MONITORINFO info = {sizeof(MONITORINFO)};
  if (!GetMonitorInfoW(MonitorFromWindow(hwnd, MONITOR_DEFAULTTONEAREST),
                       &info)) {
    SystemParametersInfoW(SPI_GETWORKAREA, 0, &info.rcWork, 0);
    info.rcMonitor = info.rcWork;
  }
  return info;
}

bool IsUsableMainRect(const RECT& rect) {
  return rect.right - rect.left >= 900 && rect.bottom - rect.top >= 600 &&
         rect.left > -10000 && rect.top > -10000 &&
         MonitorFromRect(&rect, MONITOR_DEFAULTTONULL) != nullptr;
}

// WINDOWPLACEMENT uses work-area coordinates for taskbar windows.
void OffsetPlacementRect(RECT& rect, const MONITORINFO& monitor, int direction) {
  OffsetRect(&rect, direction * (monitor.rcWork.left - monitor.rcMonitor.left),
             direction * (monitor.rcWork.top - monitor.rcMonitor.top));
}
}

#include <flutter/standard_method_codec.h>

#include "flutter/generated_plugin_registrant.h"

namespace {
flutter::EncodableValue EncodeEndpointVolume(const EndpointVolumeInfo& volume) {
  using flutter::EncodableValue;
  return EncodableValue(flutter::EncodableMap{
      {EncodableValue("available"), EncodableValue(volume.available)},
      {EncodableValue("hasHardwareVolume"),
       EncodableValue(volume.has_hardware_volume)},
      {EncodableValue("muted"), EncodableValue(volume.muted)},
      {EncodableValue("scalar"), EncodableValue(volume.scalar)},
      {EncodableValue("levelDb"), EncodableValue(volume.level_db)}});
}
}

FlutterWindow::FlutterWindow(const flutter::DartProject& project)
    : project_(project) {}

FlutterWindow::~FlutterWindow() {}

bool FlutterWindow::OnCreate() {
  if (!Win32Window::OnCreate()) {
    return false;
  }

  RECT frame = GetClientArea();

  // The size here must match the window dimensions to avoid unnecessary surface
  // creation / destruction in the startup path.
  flutter_controller_ = std::make_unique<flutter::FlutterViewController>(
      frame.right - frame.left, frame.bottom - frame.top, project_);
  // Ensure that basic setup of the controller was successful.
  if (!flutter_controller_->engine() || !flutter_controller_->view()) {
    return false;
  }
  RegisterPlugins(flutter_controller_->engine());
  mini_channel_ = std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
      flutter_controller_->engine()->messenger(), "ace_music_player/desktop_mini",
      &flutter::StandardMethodCodec::GetInstance());
  mini_channel_->SetMethodCallHandler([this](const auto& call, auto result) {
    const auto hwnd = GetHandle();
    const auto& method = call.method_name();
    if (method == "setInterceptClose") {
      const auto* enabled = call.arguments() ? std::get_if<bool>(call.arguments()) : nullptr;
      if (!enabled) {
        result->Error("invalid_arguments", "Expected bool");
        return;
      }
    } else if (method == "setInterceptMinimize" || method == "setMiniAlwaysOnTop") {
      const auto* enabled = call.arguments() ? std::get_if<bool>(call.arguments()) : nullptr;
      if (!enabled) { result->Error("invalid_arguments", "Expected bool"); return; }
      if (method == "setInterceptMinimize") {
        intercept_minimize_ = *enabled;
      } else {
        mini_always_on_top_ = *enabled;
        if (desktop_mini_mode_) {
          if (!mini_always_on_top_) {
            SetWindowPos(hwnd, HWND_NOTOPMOST, 0, 0, 0, 0,
                         SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE);
          }
          SetWindowPos(hwnd, mini_always_on_top_ ? HWND_TOPMOST : HWND_BOTTOM,
                       0, 0, 0, 0, SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE | SWP_SHOWWINDOW);
          if (flutter_controller_) flutter_controller_->ForceRedraw();
        }
      }
    } else if (method == "enterDesktopMiniMode") {
      const auto* top = call.arguments() ? std::get_if<bool>(call.arguments()) : nullptr;
      mini_always_on_top_ = top ? *top : false;
      if (!desktop_mini_mode_) {
        saved_style_ = GetWindowLongPtr(hwnd, GWL_STYLE) &
                       ~(WS_MINIMIZE | WS_MAXIMIZE);
        saved_ex_style_ = GetWindowLongPtr(hwnd, GWL_EXSTYLE);
        saved_placement_ = {sizeof(WINDOWPLACEMENT)};
        GetWindowPlacement(hwnd, &saved_placement_);
        const auto monitor = MonitorInfoForWindow(hwnd);
        saved_rect_ = {};
        GetWindowRect(hwnd, &saved_rect_);
        if (IsIconic(hwnd) || IsZoomed(hwnd) || !IsUsableMainRect(saved_rect_)) {
          saved_rect_ = saved_placement_.rcNormalPosition;
          OffsetPlacementRect(saved_rect_, monitor, 1);
        }
        if (IsIconic(hwnd) || IsZoomed(hwnd)) ShowWindow(hwnd, SW_RESTORE);
        const double scale = GetDpiForWindow(hwnd) / 96.0;
        const RECT& work = monitor.rcWork;
        const int width = static_cast<int>(380 * scale);
        const int height = static_cast<int>(86 * scale);
        const int margin = static_cast<int>(24 * scale);
        desktop_mini_mode_ = true;
        mini_was_minimized_ = false;
        mini_restore_requested_ = false;

        SetWindowLongPtr(
            hwnd, GWL_STYLE,
            (saved_style_ &
             ~(WS_CAPTION | WS_THICKFRAME | WS_MINIMIZEBOX | WS_MAXIMIZEBOX |
               WS_SYSMENU | WS_MAXIMIZE | WS_MINIMIZE)) |
                WS_POPUP | WS_VISIBLE);
        SetWindowLongPtr(
            hwnd, GWL_EXSTYLE,
            (saved_ex_style_ & ~(WS_EX_TOPMOST | WS_EX_TOOLWINDOW)) |
                WS_EX_APPWINDOW | (mini_always_on_top_ ? WS_EX_TOPMOST : 0));
        DwmSetWindowAttribute(hwnd, kCornerPreference, &kRoundedCorners,
                              sizeof(kRoundedCorners));
        SetWindowPos(hwnd, mini_always_on_top_ ? HWND_TOPMOST : HWND_BOTTOM, work.right - width - margin,
                     work.bottom - height - margin, width, height,
                     SWP_NOACTIVATE | SWP_FRAMECHANGED | SWP_SHOWWINDOW);
        RefreshFlutterView();
      }
    } else if (method == "exitDesktopMiniMode") {
      if (desktop_mini_mode_) {
        desktop_mini_mode_ = false;
        if (IsIconic(hwnd)) ShowWindow(hwnd, SW_RESTORE);

        SetWindowLongPtr(hwnd, GWL_STYLE, saved_style_ | WS_VISIBLE);
        SetWindowLongPtr(hwnd, GWL_EXSTYLE, saved_ex_style_);
        DwmSetWindowAttribute(hwnd, kCornerPreference, &kDefaultCorners,
                              sizeof(kDefaultCorners));
        WINDOWPLACEMENT placement = saved_placement_;
        RECT rect = saved_rect_;
        if (!IsUsableMainRect(rect)) {
          const auto monitor = MonitorInfoForWindow(hwnd);
          const RECT& work = monitor.rcWork;
          const double scale = GetDpiForWindow(hwnd) / 96.0;
          const LONG width = std::min(static_cast<LONG>(1180 * scale),
                                      work.right - work.left);
          const LONG height = std::min(static_cast<LONG>(740 * scale),
                                       work.bottom - work.top);
          const LONG left = work.left + (work.right - work.left - width) / 2;
          const LONG top = work.top + (work.bottom - work.top - height) / 2;
          rect = {left, top, left + width, top + height};
          placement.rcNormalPosition = rect;
          OffsetPlacementRect(placement.rcNormalPosition, monitor, -1);
          placement.showCmd = SW_SHOWNORMAL;
        }
        const bool maximized = placement.showCmd == SW_SHOWMAXIMIZED;
        if (!maximized) {
          placement.showCmd = SW_SHOWNORMAL;
          placement.flags = 0;
        }
        SetWindowPlacement(hwnd, &placement);
        SetWindowPos(hwnd, HWND_TOP, rect.left, rect.top,
                     rect.right - rect.left, rect.bottom - rect.top,
                     SWP_FRAMECHANGED | SWP_SHOWWINDOW |
                         (maximized ? SWP_NOMOVE | SWP_NOSIZE : 0));
        ShowWindow(hwnd, SW_SHOW);
        SetForegroundWindow(hwnd);
        RefreshFlutterView();
      }
    } else if (method == "startDrag") {
      if (desktop_mini_mode_ || !(GetWindowLongPtr(hwnd, GWL_STYLE) & WS_CAPTION)) {
        ReleaseCapture();
        SendMessage(hwnd, WM_NCLBUTTONDOWN, HTCAPTION, 0);
      }
    } else if (method == "forceClose") {
      force_closing_ = true;
      result->Success();
      // Defer destruction until after this channel handler returns.
      PostMessage(hwnd, WM_CLOSE, 0, 0);
      return;
    } else {
      result->NotImplemented();
      return;
    }
    result->Success();
  });
  audio_sessions_channel_ = std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
      flutter_controller_->engine()->messenger(), "ace_music_player/audio_sessions",
      &flutter::StandardMethodCodec::GetInstance());
  audio_sessions_channel_->SetMethodCallHandler([this](const auto& call, auto result) {
    const auto* id = call.arguments() ? std::get_if<std::string>(call.arguments()) : nullptr;
    if (call.method_name() == "queryEndpointVolume") {
      result->Success(EncodeEndpointVolume(QueryEndpointVolume(id ? *id : "")));
      return;
    }
    if (call.method_name() != "queryOtherActiveSessions") { result->NotImplemented(); return; }
    const auto hwnd = GetHandle();
    FinishAudioSessionsQuery(hwnd, true);
    smtc_generation_ = RequestSmtcSnapshot(hwnd, kSmtcReadyMessage);
    audio_sessions_snapshot_ = QueryOtherActiveSessions(id ? *id : "");
    audio_sessions_result_ = std::move(result);
    const bool timer_started = SetTimer(hwnd, kSmtcTimer, kSmtcTimeoutMs, nullptr) != 0;
    FinishAudioSessionsQuery(hwnd, !timer_started);
  });
  CreateTrayIcon();
  SetChildContent(flutter_controller_->view()->GetNativeWindow());

  flutter_controller_->engine()->SetNextFrameCallback([&]() {
    this->Show();
  });

  // Flutter can complete the first frame before the "show window" callback is
  // registered. The following call ensures a frame is pending to ensure the
  // window is shown. It is a no-op if the first frame hasn't completed yet.
  flutter_controller_->ForceRedraw();

  return true;
}

void FlutterWindow::FinishAudioSessionsQuery(HWND hwnd, bool allow_cached) {
  if (!audio_sessions_result_) return;
  auto apps = ReadSmtcSnapshot(smtc_generation_, allow_cached);
  if (!apps) return;
  KillTimer(hwnd, kSmtcTimer);
  auto result = std::move(audio_sessions_result_);
  auto& snapshot = audio_sessions_snapshot_;
  snapshot.smtc_playing_apps = std::move(*apps);
  flutter::EncodableList audible, active, names, all_pids, smtc_apps;
  for (auto pid : snapshot.audible_pids) audible.emplace_back(pid);
  for (auto pid : snapshot.active_unmuted_pids) active.emplace_back(pid);
  for (const auto& name : snapshot.active_app_names) names.emplace_back(name);
  for (auto pid : snapshot.all_session_pids) all_pids.emplace_back(pid);
  for (const auto& app : snapshot.smtc_playing_apps) smtc_apps.emplace_back(app);
  result->Success(flutter::EncodableValue(flutter::EncodableMap{
      {flutter::EncodableValue("audiblePids"), flutter::EncodableValue(audible)},
      {flutter::EncodableValue("activeUnmutedPids"), flutter::EncodableValue(active)},
      {flutter::EncodableValue("activeAppNames"), flutter::EncodableValue(names)},
      {flutter::EncodableValue("allSessionPids"), flutter::EncodableValue(all_pids)},
      {flutter::EncodableValue("smtcPlayingApps"), flutter::EncodableValue(smtc_apps)},
      {flutter::EncodableValue("endpointVolume"),
       EncodeEndpointVolume(snapshot.endpoint_volume)}}));
}

void FlutterWindow::OnDestroy() {
  Shell_NotifyIconW(NIM_DELETE, &tray_icon_);
  KillTimer(GetHandle(), kQuitTimer);
  KillTimer(GetHandle(), kSmtcTimer);
  audio_sessions_result_.reset();
  audio_sessions_channel_.reset();
  mini_channel_.reset();
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  if (desktop_mini_mode_ && message == WM_NCCALCSIZE) return 0;
  static const UINT taskbar_created = RegisterWindowMessageW(L"TaskbarCreated");
  if (message == taskbar_created) { CreateTrayIcon(); return 0; }
  if (message == kSmtcReadyMessage || (message == WM_TIMER && wparam == kSmtcTimer)) {
    FinishAudioSessionsQuery(hwnd, message == WM_TIMER);
    return 0;
  }
  if (message == WM_TIMER && wparam == kQuitTimer) {
    DestroyWindow(hwnd);
    ExitProcess(EXIT_SUCCESS);
  }
  if (message == kTrayMessage) {
    const UINT event = LOWORD(lparam);
    const char* method = nullptr;
    if (event == WM_LBUTTONUP || event == WM_LBUTTONDBLCLK) method = "onTrayRestoreRequested";
    if (event == WM_RBUTTONUP || event == WM_CONTEXTMENU) {
      HMENU menu = CreatePopupMenu();
      if (!menu) return 0;
      AppendMenuW(menu, MF_STRING, 1001, L"\u663E\u793A\u4E3B\u7A97\u53E3");
      AppendMenuW(menu, MF_STRING, 1002, L"\u64AD\u653E / \u6682\u505C");
      AppendMenuW(menu, MF_STRING, 1003, L"\u4E0B\u4E00\u9996");
      AppendMenuW(menu, MF_STRING, 1004, L"\u5207\u6362\u684C\u9762\u60AC\u6D6E\u7A97");
      AppendMenuW(menu, MF_SEPARATOR, 0, nullptr);
      AppendMenuW(menu, MF_STRING, 1005, L"\u5F7B\u5E95\u9000\u51FA");
      POINT point; GetCursorPos(&point);
      SetForegroundWindow(hwnd);
      const UINT command = TrackPopupMenu(menu, TPM_RETURNCMD | TPM_NONOTIFY | TPM_RIGHTBUTTON,
                                          point.x, point.y, 0, hwnd, nullptr);
      DestroyMenu(menu);
      PostMessage(hwnd, WM_NULL, 0, 0);
      switch (command) {
        case 1001: method = "onTrayRestoreRequested"; break;
        case 1002: method = "onTrayTogglePlayPause"; break;
        case 1003: method = "onTrayNextTrack"; break;
        case 1004: method = "onTrayToggleMini"; break;
        case 1005: PostMessage(hwnd, WM_CLOSE, 0, 0); break;
      }
    }
    if (method && mini_channel_) mini_channel_->InvokeMethod(method, nullptr);
    return 0;
  }
  // These constraints must run before plugins that consume the same messages.
  if (message == WM_CLOSE) {
    if (force_closing_ || !mini_channel_) {
      DestroyWindow(hwnd);
    } else if (!quit_requested_) {
      quit_requested_ = true;
      if (!SetTimer(hwnd, kQuitTimer, 600, nullptr)) {
        DestroyWindow(hwnd);
        ExitProcess(EXIT_SUCCESS);
      }
      mini_channel_->InvokeMethod("onForceQuitRequested", nullptr);
    }
    return 0;
  }
  if (message == WM_SYSCOMMAND && (wparam & 0xFFF0) == SC_MINIMIZE &&
      intercept_minimize_ && !desktop_mini_mode_ && mini_channel_) {
    mini_channel_->InvokeMethod("onMinimizeRequested", nullptr);
    return 0;
  }
  if (desktop_mini_mode_) {
    if (message == WM_SIZE && wparam == SIZE_MINIMIZED) {
      mini_was_minimized_ = true;
    }
    // Shell activation is distinct from a click on the mini controls.
    const bool shell_activation = message == WM_ACTIVATE &&
                                  LOWORD(wparam) == WA_ACTIVE &&
                                  !IsIconic(hwnd);
    const bool restored = message == WM_SIZE && wparam == SIZE_RESTORED &&
                          mini_was_minimized_ && !IsIconic(hwnd);
    const bool restore_command = message == WM_SYSCOMMAND &&
                                 (wparam & 0xFFF0) == SC_RESTORE;
    if ((shell_activation || restored || restore_command) && mini_channel_ &&
        !mini_restore_requested_) {
      mini_restore_requested_ = true;
      mini_channel_->InvokeMethod("onTrayRestoreRequested", nullptr);
    }
    if (message == WM_WINDOWPOSCHANGING && !mini_always_on_top_ &&
        !mini_restore_requested_) {
      auto* pos = reinterpret_cast<WINDOWPOS*>(lparam);
      if (!(pos->flags & SWP_NOZORDER)) pos->hwndInsertAfter = HWND_BOTTOM;
    }
  }
  if (message == WM_GETMINMAXINFO) {
    auto* info = reinterpret_cast<MINMAXINFO*>(lparam);
    const double scale = GetDpiForWindow(hwnd) / 96.0;
    info->ptMinTrackSize = {
        static_cast<LONG>((desktop_mini_mode_ ? 300 : 920) * scale),
        static_cast<LONG>((desktop_mini_mode_ ? 76 : 620) * scale)};
    return 0;
  }
  // Give Flutter, including plugins, an opportunity to handle window messages.
  if (flutter_controller_) {
    std::optional<LRESULT> result =
        flutter_controller_->HandleTopLevelWindowProc(hwnd, message, wparam,
                                                      lparam);
    if (result) {
      return *result;
    }
  }

  switch (message) {
    case WM_FONTCHANGE:
      flutter_controller_->engine()->ReloadSystemFonts();
      break;
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}

void FlutterWindow::RefreshFlutterView() {
  const RECT client = GetClientArea();
  const int width = client.right - client.left;
  const int height = client.bottom - client.top;
  if (flutter_controller_ && flutter_controller_->view()) {
    HWND view = flutter_controller_->view()->GetNativeWindow();
    MoveWindow(view, 0, 0, width, height, TRUE);
    ShowWindow(view, SW_SHOW);
    UpdateWindow(view);
  }
  PostMessage(GetHandle(), WM_SIZE, SIZE_RESTORED, MAKELPARAM(width, height));
  RedrawWindow(GetHandle(), nullptr, nullptr, RDW_INVALIDATE | RDW_UPDATENOW | RDW_ALLCHILDREN);
  if (flutter_controller_) flutter_controller_->ForceRedraw();
}
void FlutterWindow::CreateTrayIcon() {
  tray_icon_.cbSize = sizeof(tray_icon_);
  tray_icon_.hWnd = GetHandle();
  tray_icon_.uID = 1;
  tray_icon_.uFlags = NIF_MESSAGE | NIF_ICON | NIF_TIP;
  tray_icon_.uCallbackMessage = kTrayMessage;
  tray_icon_.hIcon = LoadIcon(GetModuleHandle(nullptr), MAKEINTRESOURCE(IDI_APP_ICON));
  wcscpy_s(tray_icon_.szTip, L"ACE Music Player");
  Shell_NotifyIconW(NIM_ADD, &tray_icon_);
}
