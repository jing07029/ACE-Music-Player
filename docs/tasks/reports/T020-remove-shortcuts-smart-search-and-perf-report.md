T020 已实现。移除了应用级键盘快捷键，保留中文输入法组合态。曲库搜索支持跨字段分词、繁简互通、拼音、拼写容错、相关性排序和高亮。封面与壁纸按显示尺寸解码，播放进度、歌词、频谱和黑胶动画改为局部更新。

**修改和新增文件**

- 搜索与窗口 `library_query.dart`、`app_shell.dart`
- 页面 `library_page.dart`、`lyrics_page.dart`、`pure_listening_page.dart`、`settings_page.dart`、`wallpaper_studio_page.dart`
- 组件 `audio_spectrum_bars.dart`、`desktop_mini_widget.dart`、`desktop_title_bar.dart`、`playback_bar.dart`、`rhine_disc_case.dart`、`synced_lyrics_view.dart`、`wallpaper_backdrop.dart`
- 测试 `library_query_test.dart`、`app_smoke_test.dart`、`library_management_test.dart`、`lyrics_page_test.dart`、`pure_listening_page_test.dart`、`settings_page_test.dart`
- 新增 [T020 验收报告](/D:/Code/ACE-Music-Player/docs/tasks/reports/T020-remove-shortcuts-smart-search-and-perf-report.md)

**验证结果**

- `dart format lib/ test/` 和 `git diff --check` 通过。
- `flutter analyze --no-pub` 零问题。`flutter test --no-pub --reporter expanded --concurrency 4` **184 项全部通过**。
- 快捷键残留、Windows 键盘与 IME 消息拦截、领域层依赖检查均通过。

**注意事项**

Flutter 验证通过工作区内的临时 SDK 副本和子进程适配器运行。清理命令被自动审批拦截，临时文件留在 Git 忽略的 `.dart_tool/t020-*` 下。Windows 实机输入法选词与大型曲库滚动帧率尚待人工验收。建议架构师同步更新架构文档第 5 节的 F11 描述。