# T017 — Android 端首版核心适配（原生存储/SAF、后台媒体通知栏服务与移动端触控体验）

- **所属阶段**：阶段 5（Android 端开发启动）
- **指派对象**：Codex（默认模型 `gpt-6.2-sol`）
- **前置任务**：`T016`（已完成，提交 `228af28`）
- **核心原则**：
  - 严守 **纯本地无损播放器** 初心：`android/app/src/main/AndroidManifest.xml` **禁止**声明 `INTERNET` 权限，零登录、零联网、零推荐。
  - **零破坏桌面端**：Windows 现有全部功能（172 项测试、WASAPI 独占、托盘、悬浮窗）必须 100% 保持兼容并通过；桌面专属 API（`window_manager` 等）在 Android 上绝不触发运行时调用。
  - **零新增重型第三方 Flutter 插件**：Android 权限/SAF 选目录与后台媒体前台服务均以简洁干净的原生 Kotlin（纯 Android SDK Platform API）+ Flutter `MethodChannel` 实现，避免 `pubspec.yaml` 依赖膨胀或 Gradle/AGP 冲突。

---

## 1. 任务目标与范围

### 1.1 Android 原生工程配置（`android/`）
1. **`android/app/build.gradle.kts`**：
   - 将 `minSdk` 明确设为 `24`（或 `maxOf(flutter.minSdkVersion, 24)`），保证原生 `MediaSession` / `Notification.MediaStyle` / `AudioFocusRequest`（API 26+ 分支兼容）与 `media_kit_libs_audio` 稳定运行；
   - 保持现有 `namespace = "com.example.ace_music_player"` 与 `applicationId = "com.example.ace_music_player"` 一致，避免包名错位。
2. **`android/app/src/main/AndroidManifest.xml`**：
   - 权限声明（严禁 `INTERNET`）：
     - `android.permission.READ_MEDIA_AUDIO`
     - `android.permission.READ_EXTERNAL_STORAGE`（`android:maxSdkVersion="32"`）
     - `android.permission.MANAGE_EXTERNAL_STORAGE`（附 `tools:ignore="ScopedStorage"`，用于 Android 11+ 读取同目录 `.lrc` 歌词与用户手动删除本地音频）
     - `android.permission.POST_NOTIFICATIONS`
     - `android.permission.FOREGROUND_SERVICE`
     - `android.permission.FOREGROUND_SERVICE_MEDIA_PLAYBACK`
     - `android.permission.WAKE_LOCK`
   - `<application>` 启用 `android:requestLegacyExternalStorage="true"`、`android:enableOnBackInvokedCallback="true"`。
   - 注册前台媒体服务：
     ```xml
     <service
         android:name=".AceMediaPlaybackService"
         android:exported="false"
         android:foregroundServiceType="mediaPlayback" />
     ```
3. **启动深色主题（`android/app/src/main/res/values/styles.xml`、`values-night/styles.xml`、`drawable*/launch_background.xml`）**：
   - 启动底色改为深色冷墨 `#0B0E14`，消除冷启动白屏闪眼；设置透明状态栏/导航栏与全面屏刘海适配（`shortEdges`）。

### 1.2 Android 原生存储权限与目录选择器（Kotlin + Dart）
1. **纯 Dart 路径解析工具 `lib/core/utils/android_tree_uri.dart`**（便于纯 Dart 单元测试）：
   - 实现 `resolveAndroidDocumentTreePath(String treeUri)`：
     - 支持解析 `content://com.android.externalstorage.documents/tree/primary%3AMusic%2FFLAC` → `/storage/emulated/0/Music/FLAC`
     - 支持根目录 `primary:` → `/storage/emulated/0`
     - 支持外置 SD 卡卷标 `XXXX-XXXX%3ALossless` → `/storage/XXXX-XXXX/Lossless`
     - 正确 URL Decode 中文目录名（如 `primary%3A%E9%9F%B3%E4%B9%90%2F%E6%97%A0%E6%8D%9F` → `/storage/emulated/0/音乐/无损`）
     - 拒绝包含 `..` 路径穿越段或非 `externalstorage.documents` 的虚拟 URI（返回 `null`）。
2. **原生 Kotlin `android/app/src/main/kotlin/com/example/ace_music_player/AndroidStorageBridge.kt`**（接入 `MainActivity.kt` 的 `MethodChannel("ace_music_player/android_storage")`）：
   - `checkPermissions`：返回 Map `{audioGranted: bool, allFilesGranted: bool, notificationGranted: bool, sdkInt: int}`。
   - `requestAudioPermissions`：API 33+ 请求 `READ_MEDIA_AUDIO` + `POST_NOTIFICATIONS`；API ≤ 32 请求 `READ_EXTERNAL_STORAGE`；返回最新权限状态 Map。
   - `requestAllFilesAccess`：API 30+ 跳转 `ACTION_MANAGE_APP_ALL_FILES_ACCESS_PERMISSION`（带当前包名 URI，失败兜底 `ACTION_MANAGE_ALL_FILES_ACCESS_PERMISSION`）。
   - `openAppSettings`：打开系统应用设置页。
   - `pickDirectoryPath`：启动 `Intent(Intent.ACTION_OPEN_DOCUMENT_TREE)`（带 `FLAG_GRANT_READ_URI_PERMISSION | FLAG_GRANT_PERSISTABLE_URI_PERMISSION`），在 `onActivityResult` 中持久化权限并把 `treeUri`（按与 Dart 一致的规则）解析为真实文件系统路径返回；若无法解析为本机真实路径则通过 `result.error("UNSUPPORTED_URI", "请选择本机存储或 SD 卡中的音乐文件夹", uri.toString())` 给出清晰提示。
   - `detectCommonMusicDirectories`：检查常见本机路径（`/storage/emulated/0/Music`、`/storage/emulated/0/Download`、`/storage/emulated/0/KuGou`、`/storage/emulated/0/Netease/cloudmusic/Music`、`/storage/emulated/0/QQMusic`），返回实际存在且可读的目录列表。
3. **Dart 统一文件与目录选择器 `lib/core/platform/local_file_picker.dart`**（配合 Riverpod Provider `localFilePickerProvider`）：
   - 定义不可变模型 `AndroidStoragePermissionStatus`（`audioGranted`, `allFilesGranted`, `notificationGranted`, `sdkInt`，非 Android 时全部视为已授权）。
   - 定义抽象接口 `LocalFilePicker` 与默认实现 `PlatformLocalFilePicker`：
     - `bool get isAndroid`
     - `Future<String?> pickDirectoryPath()`：桌面端走 `file_selector.getDirectoryPath()`；Android 端先校验/请求权限，再走 `ace_music_player/android_storage` 的 `pickDirectoryPath`。
     - `Future<String?> pickLyricFile()`：调 `file_selector.openFile`，**必须同时传入 `extensions: ['lrc']` 与 `mimeTypes: ['text/plain', 'application/octet-stream', '*/*']`**，防止 Android 文件选择器置灰 `.lrc` 文件！
     - `Future<String?> pickWallpaperImage()`：调 `file_selector.openFile`，**必须同时传入 `extensions` 与 `mimeTypes: ['image/*']`**！
     - `Future<AndroidStoragePermissionStatus> checkStoragePermissions()`
     - `Future<AndroidStoragePermissionStatus> requestAudioPermissions()`
     - `Future<void> requestAllFilesAccess()`
     - `Future<void> openAppSettings()`
     - `Future<List<String>> detectCommonMusicDirectories()`
   - 将 `lib/presentation/pages/library_page.dart`、`lib/presentation/pages/lyrics_page.dart`、`lib/presentation/pages/wallpaper_studio_page.dart` 中直接调用 `getDirectoryPath()` / `openFile()` 的地方全部切换为经由 `localFilePickerProvider` 调用（保留现有 Widget 构造函数里的可选回调参数，确保所有旧测试零破坏！）。

### 1.3 Android 后台媒体前台服务、通知栏/锁屏控制、音频焦点与耳机拔出保护
1. **原生 Kotlin `android/app/src/main/kotlin/com/example/ace_music_player/AceMediaPlaybackService.kt`**：
   - 使用纯 Android SDK Platform API（`android.app.Service`、`android.media.session.MediaSession`、`android.media.MediaMetadata`、`android.media.session.PlaybackState`、`android.app.Notification.MediaStyle`、`android.media.AudioManager`、`android.os.PowerManager.WakeLock`），零额外 Maven 依赖。
   - **前台通知栏与锁屏控制**：
     - 创建通知渠道 `ace_playback`（`IMPORTANCE_LOW`、无铃声震动）。
     - 展示曲名、歌手、专辑、采样缩放后的专辑封面（从 `coverCachePath` 安全读取并限制最大边长 `256px` 防止 OOM），带「上一首 / 播放暂停 / 下一首」三个动作按钮，点击主体返回 `MainActivity`。
     - 播放时 `startForeground`（API 29+ 显式传入 `ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK`）并获取 `PARTIAL_WAKE_LOCK`；暂停时释放 WakeLock、允许通知被划掉（`stopForeground(STOP_FOREGROUND_DETACH)`）；停止或销毁时彻底取消通知并释放 `MediaSession` 与音频焦点。
   - **音频焦点与耳机拔出防公放**：
     - 注册 `AudioManager.ACTION_AUDIO_BECOMING_NOISY` 广播接收器：拔出耳机/断开蓝牙时立即向 Flutter 下发 `pause`。
     - 播放开始申请 `AUDIOFOCUS_GAIN`（API 26+ 用 `AudioFocusRequest`，API 24–25 用兼容重载）：
       - 永久/短暂丢失焦点（`AUDIOFOCUS_LOSS` / `AUDIOFOCUS_LOSS_TRANSIENT`）→ 发 `pause`；
       - 闪避（`AUDIOFOCUS_LOSS_TRANSIENT_CAN_DUCK`）→ 发 `duckStart`；焦点恢复 → 发 `duckEnd`。
   - **双向通信桥**：通过 `MainActivity.kt` 注册 `MethodChannel("ace_music_player/android_media")`：
     - Flutter → Native：`updatePlaybackState`（Map：`trackId`, `title`, `artist`, `album`, `coverPath`, `isPlaying`, `positionMs`, `durationMs`）、`stopService`。
     - Native → Flutter：`onMediaAction`（Map：`action` 取值 `'play' | 'pause' | 'togglePlayPause' | 'next' | 'previous' | 'seek' | 'stop' | 'duckStart' | 'duckEnd'`，以及可选 `positionMs`）。
2. **Dart 侧桥接 `lib/core/platform/android_media_bridge.dart`** + 接入 `PlaybackNotifier`：
   - 定义 `AndroidMediaCommand` 与抽象接口 `AndroidMediaBridge`（默认实现 `NativeAndroidMediaBridge` 在非 Android 平台为纯 no-op，Provider 为 `androidMediaBridgeProvider`）。
   - 在 `PlaybackNotifier` 中订阅 `androidMediaBridge.commandStream`：
     - 收到 `play` / `pause` / `togglePlayPause` / `next` / `previous` / `seek` / `stop` 时执行对应播放控制；
     - 收到 `duckStart` 时临时压低音频引擎输出音量至当前音量的 `25%`（**不修改用户 UI 滑条与持久化偏好**），收到 `duckEnd` 恢复原音量！
   - 当曲目、播放状态、总时长或用户主动 Seek 变化时，将元数据推送到 `androidMediaBridge.updatePlaybackState(...)`（高频 `positionStream` 仅做轻量节流同步，如每 5 秒或在切歌/播放状态变化/Seek 时立即同步，避免高频跨端调用）。

### 1.4 Android 端音频路径文案、全面屏沉浸与触控交互
1. **`lib/main.dart`**：
   - 在 `Platform.isAndroid` 时调用 `SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge)` 与透明深色 `SystemUiOverlayStyle`，让自定义壁纸铺满状态栏与底部手势条区域。
2. **`lib/domain/models/audio_signal_path.dart`**：
   - 新增枚举 `AudioSignalVerdict.mobileDirect('Android 本地无损输出')`；
   - 在 `AudioSignalPath.evaluate(...)` 中，当 `!dspActive && !exclusive` 且 `driver` 属于 Android 音频后端（`audiotrack` / `opensles` / `aaudio`）时，判定为 `AudioSignalVerdict.mobileDirect`，避免在手机上误报 Windows 共享混音器提示；同步更新 `SettingsPage` 中 `verdictColor` 的 `switch` 覆盖该枚举。
3. **Android 专属设置与曲库导入引导**：
   - `lib/presentation/pages/library_page.dart`：在 Android 端（通过 `localFilePickerProvider.isAndroid` 判断，便于 Widget 测试模拟 Android 态！）于空曲库或顶部操作区提供紧凑的权限提示条（未授权时一键授权）及「快速扫描本机音乐目录」入口（点击探测并一键添加常用目录）。
   - `lib/presentation/pages/settings_page.dart`：
     - 当 `!desktop`（移动端/Android）时：
       - 在音频区隐藏 Windows 专属的 WASAPI 独占模式切换与输出设备下拉框，保留实时信号路径卡、10 段 ISO 均衡器与动态响度均衡，并展示简洁的 Android 后台通知栏播放与耳机拔出自动暂停说明；
       - 隐藏桌面专属的「窗口与显示设置」和「桌面快捷键」卡片；
       - 新增 **「ANDROID // 存储权限与本机曲库」** 卡片：显示音频读取权限状态、可选「所有文件访问（用于读取同目录 `.lrc` 歌词）」开关按钮与一键打开系统应用设置。
4. **纯净听歌页移动端触控手势（`lib/presentation/pages/pure_listening_page.dart`）**：
   - 非桌面端（`!desktop`）隐藏顶栏按钮中的 `(Esc)` 键盘后缀（改为简洁 `'返回'`）；
   - 在非桌面端支持手势交互（使用 `GestureDetector` 包裹舞台非滚动区，且确保不抢占 `SyncedLyricsView` 上下滚动）：
     - 水平快速滑动（`onHorizontalDragEnd` 速度阈值 `> 260 px/s`）：左滑下一首、右滑上一首；
     - 向下快速滑动退出纯净听歌页（放在顶栏或封面区，避免与歌词垂直滚动冲突）。

---

## 2. 测试与验收标准（必须全部通过）

1. **新增单元测试**：
   - `test/unit/android_tree_uri_test.dart`：覆盖 `primary:`、`primary:Music/FLAC`、中文 URL 编码目录、外置 SD 卡卷标、非法/穿越路径 `..`、非 `externalstorage` URI 返回 `null`。
   - `test/unit/android_media_bridge_test.dart`（或在 `playback_notifier_test.dart` 新增测试）：
     - 验证来自 `AndroidMediaBridge` 的 `play`/`pause`/`togglePlayPause`/`next`/`previous`/`seek` 控制指令正确驱动 `PlaybackNotifier`；
     - 验证 `duckStart` / `duckEnd` 临时压低再恢复音频输出音量，且**不改写** `state.volume` 和持久化偏好；
     - 验证曲目与播放状态变更会同步推送至 `AndroidMediaBridge`。
   - `test/unit/audio_effect_test.dart`：补充 `audiotrack` / `aaudio` / `opensles` 驱动判定为 `AudioSignalVerdict.mobileDirect` 的断言。
2. **新增 / 更新 Widget 测试**：
   - `test/widget/android_mobile_ux_test.dart`（新增，以 `Size(390, 844)` + fake `DesktopWindowController(isDesktop: false)` + fake `LocalFilePicker(isAndroid: true)` 模拟真实 Android 手机）：
     - 验证空曲库与设置页展示 Android 存储权限卡、快速扫描目录入口，并隐藏 Windows 独占与桌面快捷键卡片；
     - 验证点击选择音乐目录、导入歌词、选择壁纸均通过 `LocalFilePicker` 执行；
     - 验证纯净听歌页在手机端显示简洁 `'返回'`（无 `(Esc)`），左右滑动切换上下曲，零布局溢出。
3. **命令与静态校验（全部零报错通过）**：
   - `dart format lib/ test/`
   - `flutter analyze`（0 issues）
   - `flutter test`（全部通过，覆盖全部已有 172 项 + 新增 Android 单元/组件测试）
   - `lib/domain/` 纯净性检查通过
   - 验证 `android/app/src/main/AndroidManifest.xml` 不含 `INTERNET` 权限，且包含 `AceMediaPlaybackService`、`READ_MEDIA_AUDIO`、`FOREGROUND_SERVICE_MEDIA_PLAYBACK`
   - 核查 Kotlin 文件语法完整、包名与导入准确（`com.example.ace_music_player`）；如本机无 Android SDK 无法跑 Gradle，请在报告中如实说明（待配置 Android SDK 后可直接执行 `flutter build apk --release`）。
   - `git diff --check` 无空白问题
4. **交付总结**：在 `docs/tasks/reports/T017-android-foundation-media-service-and-mobile-ux-report.md` 输出验收报告。
