已完成 T012：音频管线升级、自动防削波余量、Windows 独占开关，以及本地歌单管理、排序与播放。

修改/新增文件清单（按目录列出）：

| 目录 | 文件 |
|---|---|
| `lib/core/utils/` | `audio_filter_builder.dart` |
| `lib/domain/models/` | `audio_effect_config.dart`、`library_sort.dart`、新增 `playlist.dart` |
| `lib/domain/repositories/` | 新增 `playlist_repository.dart` |
| `lib/data/storage/` | 新增 `playlist_repository_impl.dart` |
| `lib/services/audio/` | `audio_player_service.dart`、`media_kit_audio_player_service.dart` |
| `lib/presentation/providers/` | `audio_effect_provider.dart`、`playback_provider.dart`、新增 `playlist_provider.dart` |
| `lib/presentation/pages/` | `library_page.dart`、`settings_page.dart`、新增 `playlists_page.dart` |
| `lib/presentation/` | `shell/app_shell.dart`、`widgets/ace_icons.dart` |
| `test/support/` | `playback_fakes.dart` |
| `test/unit/` | `audio_effect_test.dart`、`audio_effect_notifier_test.dart`、新增 `playlist_test.dart` |
| `test/widget/` | `settings_page_test.dart`、新增 `playlists_page_test.dart` |

验证结果：

- `dart format --output=none --set-exit-if-changed lib/ test/`：通过。
- `flutter analyze`：0 issues。
- `flutter test --reporter compact`：141 项全部通过。
- `flutter build windows --debug`：构建成功。
- `git diff --check`：通过；Domain 层无违禁依赖。

注意：蓝牙杂音改善和 WASAPI 独占仍需实机验收；启用 DSP 或音量衰减时不属于位完美输出。建议架构师将架构文档中的 `floatp` 更新为 `doublep`。本次未修改 `AGENTS.md`、`docs/`、`scripts/`，保留原有未跟踪报告文件。