T004 已完成：壁纸导入与取色、配置持久化、四层背景、实时设置面板及曲库列表虚拟化均已实现。

新增文件（9 个）：

- `lib/domain/models/wallpaper_config.dart`
- `lib/core/theme/app_theme.dart`
- `lib/services/wallpaper/wallpaper_service.dart`
- `lib/presentation/providers/wallpaper_provider.dart`
- `lib/presentation/widgets/wallpaper_backdrop.dart`
- `lib/presentation/pages/wallpaper_studio_page.dart`
- `test/unit/wallpaper_config_test.dart`
- `test/unit/wallpaper_service_test.dart`
- `test/unit/wallpaper_notifier_test.dart`

修改文件（9 个）：

- `lib/app.dart`
- `lib/domain/repositories/settings_repository.dart`
- `lib/data/storage/settings_repository_impl.dart`
- `lib/presentation/pages/library_page.dart`
- `lib/presentation/shell/app_shell.dart`
- `lib/presentation/widgets/glass_panel.dart`
- `lib/presentation/widgets/playback_bar.dart`
- `test/support/playback_fakes.dart`
- `test/widget/app_smoke_test.dart`

验证结果：

- `flutter analyze`：0 issues。
- `flutter test`：48 项全部通过，覆盖三种尺寸及 400 首曲目的惰性渲染。
- `flutter build windows --debug`：成功。
- 格式检查、`git diff --check`：通过。

现有文档改动已保留，未修改 `docs/`、`scripts/` 或歌词功能。无已知阻塞问题；macOS/Android 尚未实机验证，建议架构师人工验收实际壁纸下的视觉效果。