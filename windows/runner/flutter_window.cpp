#include "flutter_window.h"

#include <optional>
#include <shobjidl.h>
#include <shellapi.h>
#include <wrl/client.h>
#include "resource.h"
#include "audio_session_monitor.h"
namespace {
constexpr UINT kTrayMessage = WM_APP + 101;
constexpr UINT_PTR kQuitTimer = 101;
void SetTaskbarButtonVisible(HWND hwnd, bool visible) {
  Microsoft::WRL::ComPtr<ITaskbarList> taskbar;
  if (SUCCEEDED(CoCreateInstance(CLSID_TaskbarList, nullptr, CLSCTX_INPROC_SERVER,
                                IID_PPV_ARGS(&taskbar))) && SUCCEEDED(taskbar->HrInit())) {
    if (visible) taskbar->AddTab(hwnd); else taskbar->DeleteTab(hwnd);
  }
}
}

#include <flutter/standard_method_codec.h>

#include "flutter/generated_plugin_registrant.h"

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
      intercept_close_ = *enabled;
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
        saved_style_ = GetWindowLongPtr(hwnd, GWL_STYLE);
        saved_ex_style_ = GetWindowLongPtr(hwnd, GWL_EXSTYLE);
        saved_placement_.length = sizeof(WINDOWPLACEMENT);
        GetWindowPlacement(hwnd, &saved_placement_);
        GetWindowRect(hwnd, &saved_rect_);
        ShowWindow(hwnd, SW_RESTORE);
        const double scale = GetDpiForWindow(hwnd) / 96.0;
        RECT work = {};
        MONITORINFO monitor_info = {sizeof(MONITORINFO)};
        const HMONITOR monitor =
            MonitorFromWindow(hwnd, MONITOR_DEFAULTTONEAREST);
        if (monitor && GetMonitorInfoW(monitor, &monitor_info)) {
          work = monitor_info.rcWork;
        } else {
          SystemParametersInfo(SPI_GETWORKAREA, 0, &work, 0);
        }
        const int width = static_cast<int>(350 * scale);
        const int height = static_cast<int>(88 * scale);
        const int margin = static_cast<int>(24 * scale);
        desktop_mini_mode_ = true;

        SetWindowLongPtr(
            hwnd, GWL_STYLE,
            (saved_style_ &
             ~(WS_CAPTION | WS_THICKFRAME | WS_MINIMIZEBOX | WS_MAXIMIZEBOX |
               WS_SYSMENU | WS_MAXIMIZE | WS_MINIMIZE)) |
                WS_POPUP | WS_VISIBLE);
        SetWindowLongPtr(
            hwnd, GWL_EXSTYLE,
            (saved_ex_style_ & ~(WS_EX_TOPMOST | WS_EX_APPWINDOW)) |
                WS_EX_TOOLWINDOW | (mini_always_on_top_ ? WS_EX_TOPMOST : 0));
        SetTaskbarButtonVisible(hwnd, false);
        // Explicitly leave the topmost band before pinning to the bottom.
        if (!mini_always_on_top_) SetWindowPos(hwnd, HWND_NOTOPMOST, 0, 0, 0, 0,
                     SWP_NOMOVE | SWP_NOSIZE | SWP_NOACTIVATE);
        SetWindowPos(hwnd, mini_always_on_top_ ? HWND_TOPMOST : HWND_BOTTOM, work.right - width - margin,
                     work.bottom - height - margin, width, height,
                     SWP_NOACTIVATE | SWP_FRAMECHANGED | SWP_SHOWWINDOW);
        RefreshFlutterView();
      }
    } else if (method == "exitDesktopMiniMode") {
      if (desktop_mini_mode_) {
        desktop_mini_mode_ = false;

        SetWindowLongPtr(hwnd, GWL_STYLE, saved_style_ | WS_VISIBLE);
        SetWindowLongPtr(hwnd, GWL_EXSTYLE, saved_ex_style_);
        SetTaskbarButtonVisible(hwnd, true);
        WINDOWPLACEMENT placement = saved_placement_;
        placement.length = sizeof(WINDOWPLACEMENT);
        if (placement.showCmd == SW_HIDE ||
            placement.showCmd == SW_SHOWMINIMIZED) {
          placement.showCmd = SW_SHOWNORMAL;
        }
        if (placement.showCmd == SW_SHOWMAXIMIZED) {
          SetWindowPlacement(hwnd, &placement);
          SetWindowPos(hwnd, HWND_TOP, 0, 0, 0, 0,
                       SWP_NOMOVE | SWP_NOSIZE | SWP_FRAMECHANGED |
                           SWP_SHOWWINDOW);
        } else {
          SetWindowPlacement(hwnd, &placement);
          SetWindowPos(hwnd, HWND_TOP, saved_rect_.left, saved_rect_.top,
                       saved_rect_.right - saved_rect_.left,
                       saved_rect_.bottom - saved_rect_.top,
                       SWP_FRAMECHANGED | SWP_SHOWWINDOW);
        }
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
      intercept_close_ = false;
      desktop_mini_mode_ = false;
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
  audio_sessions_channel_->SetMethodCallHandler([](const auto& call, auto result) {
    if (call.method_name() != "queryOtherActiveSessions") { result->NotImplemented(); return; }
    const auto* id = call.arguments() ? std::get_if<std::string>(call.arguments()) : nullptr;
    const auto snapshot = QueryOtherActiveSessions(id ? *id : "");
    flutter::EncodableList audible, active, names;
    for (auto pid : snapshot.audible_pids) audible.emplace_back(pid);
    for (auto pid : snapshot.active_unmuted_pids) active.emplace_back(pid);
    for (const auto& name : snapshot.active_app_names) names.emplace_back(name);
    result->Success(flutter::EncodableValue(flutter::EncodableMap{
      {flutter::EncodableValue("audiblePids"), flutter::EncodableValue(audible)},
      {flutter::EncodableValue("activeUnmutedPids"), flutter::EncodableValue(active)},
      {flutter::EncodableValue("activeAppNames"), flutter::EncodableValue(names)}}));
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

void FlutterWindow::OnDestroy() {
  Shell_NotifyIconW(NIM_DELETE, &tray_icon_);
  KillTimer(GetHandle(), kQuitTimer);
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
  if (message == WM_TIMER && wparam == kQuitTimer) {
    force_closing_ = true;
    DestroyWindow(hwnd);
    return 0;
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
        case 1005: method = "onTrayQuitRequested"; break;
      }
    }
    if (method && mini_channel_) mini_channel_->InvokeMethod(method, nullptr);
    return 0;
  }
  // These constraints must run before plugins that consume the same messages.
  if (message == WM_CLOSE && force_closing_) {
    DestroyWindow(hwnd);
    return 0;
  }
  if (message == WM_CLOSE && (!intercept_close_ || desktop_mini_mode_)) {
    if (!quit_requested_ && mini_channel_) {
      quit_requested_ = true;
      SetTimer(hwnd, kQuitTimer, 600, nullptr);
      mini_channel_->InvokeMethod("onForceQuitRequested", nullptr);
    } else if (!mini_channel_) {
      DestroyWindow(hwnd);
    }
    return 0;
  }
  if (message == WM_CLOSE && intercept_close_ && !desktop_mini_mode_) {
    if (mini_channel_) {
      mini_channel_->InvokeMethod("onCloseRequested", nullptr);
    }
    return 0;
  }
  if (message == WM_SYSCOMMAND && (wparam & 0xFFF0) == SC_MINIMIZE &&
      intercept_minimize_ && !desktop_mini_mode_ && mini_channel_) {
    mini_channel_->InvokeMethod("onMinimizeRequested", nullptr);
    return 0;
  }
  if (desktop_mini_mode_ && message == WM_WINDOWPOSCHANGING) {
    auto* pos = reinterpret_cast<WINDOWPOS*>(lparam);
    pos->hwndInsertAfter = mini_always_on_top_ ? HWND_TOPMOST : HWND_BOTTOM;
    pos->flags &= ~SWP_NOZORDER;
  }
  if (desktop_mini_mode_ && message == WM_GETMINMAXINFO) {
    auto* info = reinterpret_cast<MINMAXINFO*>(lparam);
    const double scale = GetDpiForWindow(hwnd) / 96.0;
    info->ptMinTrackSize = {static_cast<LONG>(260 * scale), static_cast<LONG>(72 * scale)};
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
