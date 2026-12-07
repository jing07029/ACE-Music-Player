T017 已实现 Android 存储权限与 SAF 目录选择、曲库快速扫描、后台播放与锁屏控制，以及移动端纯净听歌手势。耳机拔出或蓝牙断开会暂停播放，音频焦点闪避会将输出降至当前音量的 25%，滑条和已保存音量保持原值。

### 修改与新增文件

- `android/app/` 下的 `build.gradle.kts`、`src/main/AndroidManifest.xml`、`MainActivity.kt`、`AndroidStorageBridge.kt`、`AceMediaPlaybackService.kt`，以及 `drawable{,-v21}/launch_background.xml`、`values{,-night,-v31}/styles.xml`
- `lib/` 下的 `main.dart`、`core/platform/{android_media_bridge,local_file_picker,platform_service}.dart`、`core/utils/android_tree_uri.dart`、`domain/models/audio_signal_path.dart`
- `lib/presentation/` 下的 `pages/{library_page,lyrics_page,pure_listening_page,settings_page,wallpaper_studio_page}.dart`、`providers/{library_provider,playback_provider}.dart`
- `lib/services/audio/` 下的 `audio_player_service.dart`、`media_kit_audio_player_service.dart`
- `test/` 下的 `support/playback_fakes.dart`、`unit/{android_media_bridge,android_tree_uri,audio_effect}_test.dart`、`widget/android_mobile_ux_test.dart`
- [T017 验收报告](/D:/Code/ACE-Music-Player/docs/tasks/reports/T017-android-foundation-media-service-and-mobile-ux-report.md)

### 验证结果

- `dart format lib/ test/`、`git diff --check`、领域层依赖检查和 Android 主清单检查均通过。主清单无 `INTERNET` 权限。
- `flutter analyze` 和 `flutter test` 的 CLI 启动受 Windows 子进程权限限制。直接运行 SDK 分析服务器得到 **0 个诊断**，直接用 Flutter 测试引擎运行全套测试，**183 项全部通过**。
- `flutter build apk --release` 在启动阶段受阻，当前环境也未找到可用的 Android SDK 和 JDK。**Kotlin 编译、APK 打包和真机验收仍待完成**。建议在 API 24–25 和 API 33+ 真机上重点验证 SD 卡目录、后台与锁屏控制、音频焦点切换及耳机断开。