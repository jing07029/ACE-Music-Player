T023 已实现。切歌期间导入歌词会绑定到打开选择器时的曲目。空歌词和损坏候选会回退到下一来源，暂停后手动滚动歌词会在 3.5 秒后恢复跟随。Android 歌词目录支持 SAF 持久读取，搜索清除会同步结束输入法组合态，横屏和分屏弹出键盘时会收起固定栏。壁纸导入采用 30 MB 上限、流式拷贝和解码校验，配置保存成功后才清理旧副本。

**修改和新增文件**

- Android：`android/app/build.gradle.kts`、`AndroidStorageBridge.kt`，新增 `AndroidSafPaths.kt`、`AndroidSafPathsTest.kt`。
- 平台与数据：`local_file_picker.dart`、`lrc_parser.dart`、`lyric_matcher.dart`、`lyric_repository_impl.dart`，新增 `android_saf_storage.dart`。
- 界面与壁纸：`library_page.dart`、`lyrics_page.dart`、`lyric_provider.dart`、`wallpaper_provider.dart`、`app_shell.dart`、`synced_lyrics_view.dart`、`wallpaper_service.dart`。
- 测试：`lrc_parser_test.dart`、`lyric_matcher_test.dart`、`lyric_notifier_test.dart`、`wallpaper_notifier_test.dart`、`wallpaper_service_test.dart`、`android_mobile_ux_test.dart`、`lyrics_page_test.dart`。

**验证结果**

- `dart format --output=none --set-exit-if-changed`、`git diff --check` 均通过。核对了 Android 主清单，仍无 `INTERNET` 权限。
- `flutter analyze --no-pub` 和 `flutter test --no-pub` 受本机沙箱限制。改用 Dart Analysis Server 和 `flutter_tester` 直接验证，111 个 Dart 文件零诊断，32 个测试套件共 210 项全部通过。
- 使用 `K2JVMCompiler` 编译 Android SAF 原生代码，通过 `JUnitCore` 执行了 3 项路径和 URI 边界测试，全部通过。

**待验收**：Android 13–16 实机尚未验证。建议优先检查仅授予歌词目录 SAF 权限后，重启应用仍能读取 `.lrc`。