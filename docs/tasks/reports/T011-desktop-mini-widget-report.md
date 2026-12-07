T011 已完成，实现关闭转桌面悬浮窗、底层 Z-Order 锁定、播放控制、拖动、还原和彻底退出。

修改/新增文件（12 个）：

- `lib/core/platform/platform_service.dart`
- `lib/domain/models/window_preferences.dart`
- `lib/presentation/providers/window_provider.dart`
- `lib/presentation/pages/settings_page.dart`
- `lib/presentation/shell/app_shell.dart`
- `lib/presentation/widgets/desktop_mini_widget.dart`（新增）
- `windows/runner/flutter_window.h`
- `windows/runner/flutter_window.cpp`
- `test/support/playback_fakes.dart`
- `test/unit/audio_effect_test.dart`
- `test/unit/window_notifier_test.dart`
- `test/widget/desktop_mini_widget_test.dart`（新增）

验证结果：

- `flutter analyze`：0 issues
- `flutter test`：131 项全部通过
- `flutter build windows --debug`：成功，无报告警告
- Dart 格式检查、`git diff --check`：通过

注意：尚未进行真实桌面的遮挡、DPI 和拖动人工验收；macOS/Android 未实际构建。未修改 `AGENTS.md`、`docs/`、`scripts/`，已有未跟踪报告保持原样。