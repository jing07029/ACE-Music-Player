已实现 T022，覆盖存储防误覆盖与重试、删除失败明细、播放与拖动竞态、随机队列回溯、退出前音量落盘，以及 Windows 音频设备刷新和悬浮窗恢复。

**修改与新增文件**

- 新增 `lib/data/storage/atomic_file_writer.dart`、`test/unit/stability_storage_test.dart`
- 数据与平台：`lib/core/platform/platform_service.dart`、`lib/data/scanner/cover_cache_manager.dart`、`lib/data/storage/{local_json_store,library_repository_impl,playlist_repository_impl}.dart`、`lib/domain/models/playback_queue.dart`、`lib/services/audio/media_kit_audio_player_service.dart`
- 界面与状态：`lib/presentation/pages/{library_page,playlists_page,pure_listening_page,settings_page}.dart`、`lib/presentation/providers/{audio_effect,library,playback,playlist,window}_provider.dart`、`lib/presentation/shell/app_shell.dart`、`lib/presentation/widgets/{desktop_title_bar,playback_bar,precision_bar}.dart`
- Windows 原生：`windows/runner/flutter_window.cpp`
- 回归测试：`test/support/playback_fakes.dart`、`test/unit/{audio_effect_notifier,library_scanner,playback_notifier,playback_queue,playlist,window_notifier}_test.dart`、`test/widget/pure_listening_page_test.dart`

**验证**

- `flutter analyze` 和 `flutter test` 受当前环境的 SDK 写入及子进程权限限制。直接运行 Dart 分析服务得到 **0 条诊断**，使用 `flutter_tester` 执行全部用例，**200 项通过**。
- `dart format --output=none --set-exit-if-changed`、`git diff --check` 和 Windows `cl /Zs /std:c++17` 语法检查均通过。

**待实机验收**

建议在 Windows 上复核副屏拔除后的主窗口恢复，以及 WASAPI 设备热插拔和独占失败回退。