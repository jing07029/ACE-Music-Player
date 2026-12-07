已完成 T003：四种播放模式、随机回溯队列、音频服务、偏好恢复、响应式底栏及曲目播放高亮。

修改/新增文件：

- `lib/domain/models/`：`playback_mode.dart`、`playback_queue.dart`、`playback_preferences.dart`
- `lib/domain/repositories/settings_repository.dart`
- `lib/data/storage/settings_repository_impl.dart`
- `lib/services/audio/`：`audio_player_service.dart`、`media_kit_audio_player_service.dart`
- `lib/presentation/`：`providers/playback_provider.dart`、`widgets/playback_bar.dart`、`pages/library_page.dart`、`shell/app_shell.dart`
- `test/`：`support/playback_fakes.dart`、三个 `unit/playback_*_test.dart`、`widget/app_smoke_test.dart`

验证结果：

- `flutter analyze`：0 issues
- `flutter test`：32 项全部通过，覆盖三种窗口尺寸
- `flutter build windows --debug`：成功
- `git diff --check`：通过；Domain 层无 Flutter UI / media_kit 导入

注意：真实 FLAC/MP3 听音仍需人工验收；无架构契约变更。未修改 `AGENTS.md`、`docs/`、`scripts/`，保留了原有未跟踪报告。