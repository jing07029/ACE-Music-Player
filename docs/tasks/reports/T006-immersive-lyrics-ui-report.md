已完成 T006：沉浸歌词页、双语同步滚动、精确 Seek、歌词绑定/解绑、目录管理及播放条跳转。

修改/新增文件：

- `lib/data/lyrics/lyric_repository_impl.dart`
- `lib/presentation/providers/`：`library_provider.dart`、`lyric_provider.dart`
- `lib/presentation/pages/lyrics_page.dart`
- `lib/presentation/widgets/`：`synced_lyrics_view.dart`、`playback_bar.dart`
- `lib/presentation/shell/app_shell.dart`
- `test/support/playback_fakes.dart`
- `test/unit/lyric_notifier_test.dart`
- `test/widget/`：`lyrics_page_test.dart`、`app_smoke_test.dart`

验证结果：

- `flutter analyze`：0 issues。
- `flutter test`：79 项全部通过，无溢出或 pending timer。
- `flutter build windows --debug`：成功。
- `git diff --check`：通过。

无架构契约变更；原有未跟踪报告保持原状。建议架构师使用真实曲库完成试听与视觉验收。