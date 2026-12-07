已完成 T013：10 段 EQ、旧配置迁移、独占旁路、实时信号路径与设备选择，以及全屏操控、最小化悬浮窗和置顶切换。

修改/新增文件清单（同目录合并列示）：

- `lib/domain/models/`：新增 `audio_signal_path.dart`；修改 `audio_effect_config.dart`、`window_preferences.dart`
- `lib/core/`：`platform/platform_service.dart`、`utils/audio_filter_builder.dart`
- `lib/services/audio/`：`audio_player_service.dart`、`media_kit_audio_player_service.dart`
- `lib/presentation/providers/`：`audio_effect_provider.dart`、`window_provider.dart`
- `lib/presentation/pages/`：`settings_page.dart`、`pure_listening_page.dart`
- `lib/presentation/`：`shell/app_shell.dart`、`widgets/desktop_title_bar.dart`、`widgets/playback_bar.dart`
- `windows/runner/`：`flutter_window.cpp`、`flutter_window.h`
- `test/support/`：`playback_fakes.dart`
- `test/unit/`：`audio_effect_test.dart`、`audio_effect_notifier_test.dart`、`window_notifier_test.dart`
- `test/widget/`：`settings_page_test.dart`、`pure_listening_page_test.dart`、`desktop_mini_widget_test.dart`

验证结果：

- `dart format --output=none --set-exit-if-changed lib/ test/`：通过
- `flutter analyze`：0 issues
- `flutter test`：151 项全部通过
- `flutter build windows --debug`：成功
- `git diff --check`、Domain 依赖检查：通过

注意：真实 DAC 的独占输出效果及 Windows 桌面层级显示仍需实机验收。未修改 `AGENTS.md`、`docs/`、`scripts/`，原有未跟踪报告已保留。