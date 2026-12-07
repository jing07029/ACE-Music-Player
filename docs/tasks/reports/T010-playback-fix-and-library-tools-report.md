已完成 T010：播放滤镜修复、纯净舞台精简、本地搜索、排序持久化及批量管理。

文件清单（以下均为 `.dart`）：

- `lib/core/utils/`：`audio_filter_builder`、新增 `library_query`
- `lib/domain/models/`：`library_index`、新增 `library_sort`
- `lib/domain/repositories/`：`library_repository`、`settings_repository`
- `lib/data/scanner/`：`music_library_scanner`
- `lib/data/storage/`：`library_repository_impl`、`settings_repository_impl`
- `lib/services/audio/`：`audio_player_service`、`media_kit_audio_player_service`
- `lib/presentation/providers/`：`audio_effect_provider`、`library_provider`、`playback_provider`
- `lib/presentation/pages/`：`library_page`、`pure_listening_page`
- `lib/presentation/widgets/`：`synced_lyrics_view`
- `test/support/`：`playback_fakes`
- `test/unit/`：`audio_effect_test`、`audio_effect_notifier_test`；新增 `library_query_test`、`library_notifier_test`
- `test/widget/`：`app_smoke_test`、`settings_page_test`、`pure_listening_page_test`；新增 `library_management_test`

验证结果：

- `flutter analyze`：零问题。
- `flutter test --reporter expanded`：124 项全部通过。
- `flutter build windows --debug`：构建成功。
- `git diff --check`：通过。
- 真实 `libmpv-2.dll` 探针：10 条生成滤镜链均解码测试 WAV 至结束，零错误。

建议架构师同步 `ARCHITECTURE.md` §4.4 的旧滤镜说明；本次遵守范围限制，未修改文档。带封面 FLAC/MP3 的实际试听仍建议纳入人工验收。