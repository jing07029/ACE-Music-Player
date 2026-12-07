#ifndef RUNNER_FLUTTER_WINDOW_H_
#define RUNNER_FLUTTER_WINDOW_H_

#include <flutter/dart_project.h>
#include <flutter/flutter_view_controller.h>

#include <memory>
#include <shellapi.h>
#include <flutter/method_channel.h>
#include <flutter/encodable_value.h>

#include "audio_session_monitor.h"
#include "win32_window.h"

// A window that does nothing but host a Flutter view.
class FlutterWindow : public Win32Window {
 public:
  // Creates a new FlutterWindow hosting a Flutter view running |project|.
  explicit FlutterWindow(const flutter::DartProject& project);
  virtual ~FlutterWindow();

 protected:
  // Win32Window:
  bool OnCreate() override;
  void OnDestroy() override;
  LRESULT MessageHandler(HWND window, UINT const message, WPARAM const wparam,
                         LPARAM const lparam) noexcept override;

 private:
  void RefreshFlutterView();
  void CreateTrayIcon();
  void FinishAudioSessionsQuery(HWND hwnd, bool allow_cached);
  NOTIFYICONDATAW tray_icon_ = {};
  bool quit_requested_ = false;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> audio_sessions_channel_;
  std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> audio_sessions_result_;
  OtherAudioSessionsSnapshot audio_sessions_snapshot_;
  uint64_t smtc_generation_ = 0;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> mini_channel_;
  bool intercept_minimize_ = false;
  bool mini_always_on_top_ = false;
  bool force_closing_ = false;
  bool desktop_mini_mode_ = false;
  bool mini_was_minimized_ = false;
  bool mini_restore_requested_ = false;
  LONG_PTR saved_style_ = 0;
  LONG_PTR saved_ex_style_ = 0;
  WINDOWPLACEMENT saved_placement_ = {sizeof(WINDOWPLACEMENT)};
  RECT saved_rect_ = {};
  // The project to run.
  flutter::DartProject project_;

  // The Flutter instance hosted by this window.
  std::unique_ptr<flutter::FlutterViewController> flutter_controller_;
};

#endif  // RUNNER_FLUTTER_WINDOW_H_
