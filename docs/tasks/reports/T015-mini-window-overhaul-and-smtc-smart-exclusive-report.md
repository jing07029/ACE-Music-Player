已完成 T015。主窗口和悬浮窗点击关闭都会停播并退出，最小化可按设置切换为 380×86 悬浮窗。Windows Runner 统一管理最小尺寸，保留任务栏图标并处理窗口还原。智能自动独占通过 SMTC 与 Core Audio 检测其他软件的音频请求，让出后保留 6 个轮询周期（约 5.4 秒）的共享缓冲。

**修改文件（18 个）**

- `lib/core/` 下的 `platform/audio_session_monitor.dart`、`platform/platform_service.dart`、`utils/smart_exclusive_arbiter.dart`
- `lib/domain/models/window_preferences.dart`
- `lib/presentation/` 下的 `pages/settings_page.dart`、`providers/audio_effect_provider.dart`、`providers/window_provider.dart`、`widgets/desktop_mini_widget.dart`
- `windows/runner/` 下的 `CMakeLists.txt`、`audio_session_monitor.cpp`、`audio_session_monitor.h`、`flutter_window.cpp`、`flutter_window.h`
- `test/unit/` 下的 `audio_effect_notifier_test.dart`、`smart_exclusive_arbiter_test.dart`、`window_notifier_test.dart`
- `test/widget/` 下的 `desktop_mini_widget_test.dart`、`settings_page_test.dart`

**验证结果**

- `dart format --output=none --set-exit-if-changed lib/ test/` 通过，99 个文件无需格式调整。
- `flutter analyze` 通过，0 issues。
- `flutter test` 通过，163 项测试全部通过。
- `flutter build windows --debug` 和 `git diff --check` 均通过。

**待实机验收**

建议架构师在 Windows 11 上复验任务栏和托盘还原、多显示器与不同 DPI 下的窗口位置，以及与浏览器、游戏同时发声时的独占让出。