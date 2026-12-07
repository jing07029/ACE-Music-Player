T016 已实现。智能自动独占和始终强制独占默认可调音量。共享与独占切换时会按 Windows 端点能力补偿系统衰减，应用静音在锁定直通时仍然有效。底栏、纯净听歌页和悬浮窗均支持滚轮调音，拖动音量会即时更新界面并防抖保存。

### 修改与新增文件

- `lib/core/`：`platform/audio_session_monitor.dart`、`platform/endpoint_volume_snapshot.dart`、`utils/audio_volume_math.dart`、`utils/smart_exclusive_arbiter.dart`
- `lib/domain/models/`：`audio_effect_config.dart`、`audio_signal_path.dart`
- `lib/services/audio/`：`audio_player_service.dart`、`media_kit_audio_player_service.dart`
- `lib/presentation/`：`pages/{pure_listening_page,settings_page}.dart`、`providers/{audio_effect_provider,playback_provider}.dart`、`shell/app_shell.dart`、`widgets/{desktop_mini_widget,playback_bar,volume_control}.dart`
- `windows/runner/`：`audio_session_monitor.h`、`audio_session_monitor.cpp`、`flutter_window.cpp`
- `test/`：`support/playback_fakes.dart`、`unit/{audio_effect_notifier,audio_effect,audio_volume_math,playback_notifier}_test.dart`、`widget/{desktop_mini_widget,playback_bar_volume,pure_listening_page,settings_page}_test.dart`
- [T016 验收报告](D:/Code/ACE-Music-Player/docs/tasks/reports/T016-seamless-exclusive-volume-and-controls-report.md)

### 验证结果

- `dart format lib/ test/`、`git diff --check` 和 `lib/domain/` 依赖纯净性检查均通过。
- `flutter analyze`、`flutter test`、`flutter build windows --debug` 均受沙箱子进程权限限制。直接运行 SDK Analysis Server 检查了 104 个 Dart 文件，**0 个诊断**。使用 SDK 前端编译器和 `flutter_tester` 运行全套测试，**172 项通过**。通过 MSBuild 验证了 Windows Runner Debug x64 的 C++ 编译与链接。

**待验收**：完整 Windows Debug 打包和真实音频端点上的响度与逐位直通。建议分别用带硬件音量的声卡和仅支持软件音量的端点，验证低系统音量、系统静音及后台应用抢占时的切换表现。