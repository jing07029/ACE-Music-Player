已完成 T008：三风格听歌舞台、配置持久化、HUD 自动隐藏、快捷键、播放入口及动效均已接入。

文件清单：

- 新增：`pure_stage_config.dart`、`pure_stage_provider.dart`、`pure_listening_page.dart`、`audio_spectrum_bars.dart`。
- 修改：`settings_repository.dart`、`settings_repository_impl.dart`、`app_shell.dart`、`lyrics_page.dart`、`playback_bar.dart`、`synced_lyrics_view.dart`、`wallpaper_backdrop.dart`。
- 测试：新增 `pure_stage_test.dart`、`pure_listening_page_test.dart`；更新 `playback_fakes.dart`、`app_smoke_test.dart`、`lyrics_page_test.dart`。

验证结果：

- `flutter analyze`：0 issues。
- `flutter test`：111 项全部通过，九组尺寸与风格组合无溢出、无遗留定时器。
- `flutter build windows --debug`：成功。
- `git diff --check`：通过；Domain 层无禁止依赖。

无阻塞问题。建议架构师使用真实曲库与明暗壁纸进行最终视觉及试听验收。未修改 `AGENTS.md`、`docs/`、`scripts/`，原有未跟踪报告已保留。