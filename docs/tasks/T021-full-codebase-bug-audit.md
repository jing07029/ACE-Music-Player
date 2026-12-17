# T021 — 全项目深度 Bug 审计（只读排查，不改代码）

## 1. 任务目标
对 **ACE Music Player** 当前 `v1.0.0` 全仓代码（Dart / Flutter、Windows Win32/C++、Android Kotlin/Manifest）进行一次**系统、彻底、逐模块的只读 Bug 审计**，排查所有潜在的功能缺陷、异步竞态、内存/句柄泄漏、跨平台边界问题、UI 崩溃/溢出隐患及数据一致性问题。

> **重要约束**：本次为**纯只读审计任务**，**严禁修改、创建或删除仓库内任何代码或文件**（最终审计报告由 `codex exec -o` 自动写入报告文件）。

## 2. 审计范围（必须全覆盖）
请按以下 6 个子系统逐一通读源码并交叉验证调用链，不得仅凭文件名猜测：

### A. 音频引擎、独占/共享切换与播放控制
- `lib/services/audio/media_kit_audio_player_service.dart`
- `lib/services/audio/audio_player_service.dart`
- `lib/presentation/providers/playback_provider.dart`
- `lib/presentation/providers/audio_effect_provider.dart`
- `lib/core/utils/audio_filter_builder.dart`
- `lib/core/utils/audio_volume_math.dart`
- `lib/core/platform/audio_session_monitor.dart`
- `lib/core/platform/endpoint_volume_snapshot.dart`
- `lib/domain/models/playback_queue.dart`、`playback_preferences.dart`、`audio_effect_config.dart`、`audio_signal_path.dart`
- `windows/runner/audio_session_monitor.h` / `.cpp`

重点检查：
1. 快速连续切歌、快速切换独占/共享模式、播放中途改 EQ/音量/进度条时的异步竞态与状态覆盖。
2. Windows WASAPI 独占 ↔ 共享切换、默认音频设备拔插或切换、音频设备不支持硬件音量时的音量计算与句柄释放。
3. 播放队列边界（空队列、单曲循环、随机洗牌重复/越界、播完最后一首、删除当前播放曲目、文件不存在/损坏时是否卡死或无限循环报错）。
4. `Timer` / `StreamSubscription` / COM 对象 / 通道资源释放与 `dispose` 顺序。

### B. Windows 原生窗口、悬浮窗与系统托盘
- `windows/runner/flutter_window.h` / `.cpp`
- `windows/runner/win32_window.h` / `.cpp`
- `windows/runner/main.cpp`
- `lib/core/platform/platform_service.dart`
- `lib/presentation/providers/window_provider.dart`
- `lib/presentation/widgets/desktop_mini_widget.dart`
- `lib/presentation/widgets/desktop_title_bar.dart`

重点检查：
1. Win32 消息循环（`WM_ACTIVATE`、`WM_CLOSE`、`WM_SIZE`、`WM_SYSCOMMAND`、`WM_DPICHANGED`、托盘回调等）是否存在误恢复、无法恢复、假死、句柄/GDI 泄漏。
2. 多显示器（含负坐标副屏、不同 DPI 缩放比例）下窗口与悬浮窗定位、尺寸恢复是否会跑到屏幕外或尺寸错乱。
3. 退出与最小化流程：关闭主窗/托盘退出/悬浮窗退出时是否正确停止音频并持久化配置，避免挂起进程或丢失配置。

### C. Android 原生服务、存储权限、SAF 与移动端 UI
- `android/app/src/main/AndroidManifest.xml`
- `android/app/src/main/kotlin/com/example/ace_music_player/MainActivity.kt`
- `android/app/src/main/kotlin/com/example/ace_music_player/AceMediaPlaybackService.kt`
- `android/app/src/main/kotlin/com/example/ace_music_player/AndroidStorageBridge.kt`
- `lib/core/platform/android_media_bridge.dart`
- `lib/core/utils/android_tree_uri.dart`
- `lib/core/platform/local_file_picker.dart`
- `lib/presentation/shell/app_shell.dart`
- `lib/presentation/widgets/playback_bar.dart`

重点检查：
1. Android 13/14/15/16（`targetSdk` / SDK 33-36）前台服务合规性、`POST_NOTIFICATIONS`、`READ_MEDIA_AUDIO` / `READ_EXTERNAL_STORAGE` 权限边界、后台启动 Service 崩溃风险（`ForegroundServiceStartNotAllowedException` 等）。
2. SAF `ACTION_OPEN_DOCUMENT_TREE` 路径解析：外置 SD 卡、非 `primary:` 卷、含特殊字符/中文/空格/百分比编码目录、权限持久化与失败兜底。
3. `MediaSession` 回调与 Flutter `MethodChannel` 生命周期（Activity 销毁重建、引擎分离、通知栏按钮回调、耳机拔出广播注销、AudioFocus 丢失后恢复逻辑）。
4. 移动端界面布局：窄屏/小屏溢出、系统状态栏/底部导航手势条遮挡、返回键行为。

### D. 曲库扫描、元数据、封面缓存、歌单与持久化
- `lib/data/scanner/music_library_scanner.dart`
- `lib/data/scanner/metadata_extractor.dart`
- `lib/data/scanner/cover_cache_manager.dart`
- `lib/data/storage/local_json_store.dart`
- `lib/data/storage/library_repository_impl.dart`
- `lib/data/storage/playlist_repository_impl.dart`
- `lib/data/storage/settings_repository_impl.dart`
- `lib/presentation/providers/library_provider.dart`
- `lib/presentation/providers/playlist_provider.dart`
- `lib/core/utils/filename_parser.dart`、`track_id.dart`

重点检查：
1. `LocalJsonStore` 原子写入在 Windows 文件占用/并发读写下的失败风险与异常恢复。
2. 扫描器面对损坏音频文件、权限拒绝目录、符号链接循环、重复目录、同名不同目录文件、大小写路径差异（Windows vs Android/macOS）时的正确性。
3. 封面缓存并发写入、损坏图片文件、磁盘残留或误删风险。
4. 歌单与曲库同步（删除目录/重扫后歌单内失效曲目处理、重命名/删除歌单边界、排序与去重）。

### E. 歌词解析、智能匹配与滚动视图
- `lib/data/lyrics/lrc_decoder.dart`
- `lib/data/lyrics/lrc_parser.dart`
- `lib/data/lyrics/lyric_matcher.dart`
- `lib/data/lyrics/lyric_repository_impl.dart`
- `lib/presentation/providers/lyric_provider.dart`
- `lib/presentation/widgets/synced_lyrics_view.dart`
- `lib/presentation/pages/lyrics_page.dart`

重点检查：
1. 编码探测（UTF-8 / BOM / GBK / 乱码回退）与 LRC 语法边界（多时间标签、同一时间戳多行翻译歌词、超过 60 分钟或 3 位毫秒、偏移量 `[offset:...]` 正负号方向、非法时间戳）。
2. 快速切歌时异步加载歌词的竞态条件（旧歌慢加载结果覆盖新歌）。
3. `SyncedLyricsView` 手动滚动防抢焦、点击跳转、歌词为空或切换曲目时 `ScrollController` / `GlobalKey` 越界或未挂载异常。

### F. 本地智能搜索、壁纸系统与各页面 UI 健壮性
- `lib/core/utils/library_query.dart`
- `lib/services/wallpaper/wallpaper_service.dart`
- `lib/presentation/providers/wallpaper_provider.dart`
- `lib/presentation/providers/pure_stage_provider.dart`
- `lib/presentation/pages/library_page.dart`、`playlists_page.dart`、`settings_page.dart`、`wallpaper_studio_page.dart`、`pure_listening_page.dart`
- `lib/presentation/widgets/` 其余全部组件
- `lib/app.dart`、`lib/main.dart`

重点检查：
1. 本地搜索在中文输入法组合态、多空格、特殊正则字符、超长查询、多音字/繁简/空标题、高亮切分越界（含 Emoji/UTF-16 代理对）下的潜在崩溃或错位。
2. 壁纸导入/删除/取色失败、图片文件被外部删除、超大图片内存占用。
3. 所有页面和组件的 `mounted` / `ref.mounted` 校验、控制器泄漏、`setState` after dispose、列表 key 冲突与潜在 `RenderFlex` 溢出。

## 3. 输出报告要求（严格遵守）
请输出一份**高度结构化、证据确凿、可直接用于排期修复**的中文审计报告，包含：

1. **审计结论总览**：
   - 按严重级别统计发现数量：`P0（崩溃/数据丢失/严重阻断）`、`P1（明确功能 Bug / 竞态 / 平台缺陷）`、`P2（边界异常 / 资源泄漏 / 体验缺陷）`、`P3（潜在隐患 / 健壮性加固）`。
   - 简要说明最值得优先修复的 Top 3~5 问题。
2. **逐条 Bug 详情（按 P0 → P1 → P2 → P3 排序）**：
   每一条必须包含：
   - **编号与标题**（如 `[P1-01] ...`）
   - **精确位置**：`文件路径:行号`（可列多个关联点）
   - **根因分析**：引用具体代码逻辑说明为什么会出错（严禁凭空猜测）
   - **触发条件 / 复现路径**：用户怎样操作或什么环境下会触发
   - **实际影响**：用户可见的现象或底层后果
   - **建议修复方案**：简洁、低风险的改动思路
3. **审计覆盖清单**：
   - 列出 A~F 六个模块检查完成情况，以及已核验确认「未发现严重问题」的关键路径。
4. **严格防误报准则**：
   - 不要凑数！不要把纯代码风格偏好或项目明确的设计取舍（如零联网、移除全局快捷键、关闭主窗直接退出、手动 WASAPI 独占）当成 Bug 报告。
   - 每条 Bug 必须在当前仓库实际源码中 100% 证实存在。
