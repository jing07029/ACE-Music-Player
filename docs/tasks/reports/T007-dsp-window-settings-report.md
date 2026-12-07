已完成 T007：DSP、音效设置页、无边框标题栏、全屏/置顶与桌面快捷键。

新增文件（11）：

- `lib/domain/models/`：`audio_effect_config.dart`、`window_preferences.dart`
- `lib/core/utils/audio_filter_builder.dart`
- `lib/presentation/providers/`：`audio_effect_provider.dart`、`window_provider.dart`
- `lib/presentation/pages/settings_page.dart`
- `lib/presentation/widgets/desktop_title_bar.dart`
- `test/unit/`：`audio_effect_test.dart`、`audio_effect_notifier_test.dart`、`window_notifier_test.dart`
- `test/widget/settings_page_test.dart`

修改文件（8）：

- `lib/core/platform/platform_service.dart`
- `lib/data/storage/settings_repository_impl.dart`
- `lib/domain/repositories/settings_repository.dart`
- `lib/services/audio/`：`audio_player_service.dart`、`media_kit_audio_player_service.dart`
- `lib/presentation/shell/app_shell.dart`
- `test/support/playback_fakes.dart`
- `test/widget/app_smoke_test.dart`

验证结果：

- `flutter analyze`：0 issues
- `flutter test`：91 项全部通过，含三尺寸布局与快捷键测试
- `flutter build windows --debug`：成功
- `git diff --check`：通过；Domain 层无禁止依赖

注意：真实音频听感和原生窗口交互仍需人工验收；macOS、Android 未进行构建验证。未修改规范、文档、脚本及原有未跟踪报告。