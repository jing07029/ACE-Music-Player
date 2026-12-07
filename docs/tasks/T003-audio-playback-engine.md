# T003 — `media_kit` 音频播放服务与播放队列引擎

- **阶段**：阶段 1（核心播放引擎 · 里程碑 M1 闭环）
- **前置条件**：`T002` 已验收完成
- **执行方**：Codex
- **验收方**：架构师（Antigravity）

## 1. 任务目标
实现基于 `media_kit` 的无损本地音频播放服务、支持四种播放模式（顺序 / 列表循环 / 单曲循环 / 随机回溯）的纯 Dart 播放队列引擎、播放偏好持久化，并替换底部播放条占位为完整可交互播放控制栏，打通 **M1（选目录扫描 → 点击曲目流畅播放无损 FLAC/MP3）** 闭环。

## 2. 具体要求

### 2.1 Domain 层（纯 Dart，严禁依赖 Flutter UI 或 `media_kit`）
1. `lib/domain/models/playback_mode.dart`：
   - 定义 `enum PlaybackMode { sequence, repeatAll, repeatOne, shuffle }`。
   - 提供稳定序列化/反序列化辅助（如 `storageKey` / `fromStorageKey`）、中文展示名（`顺序播放`、`列表循环`、`单曲循环`、`随机播放`）以及 `nextMode` 循环切换方法。
2. `lib/domain/models/playback_queue.dart`：
   - 不可变 `PlaybackQueue` 模型，包含：
     - `tracks: List<Track>`
     - `currentIndex: int`（无曲目时为 `-1`）
     - `mode: PlaybackMode`
     - `shuffleOrder: List<int>`（随机模式下的索引排列）
     - `shuffleCursor: int`（当前位于 `shuffleOrder` 中的位置）
   - 提供纯 Dart 不可变队列操作（可注入 `math.Random` 以便单元测试确定性验证）：
     - `Track? get currentTrack`
     - `PlaybackQueue setQueue(List<Track> tracks, {int startIndex = 0, PlaybackMode? mode, Random? random})`：
       - 若为 `shuffle` 模式，使用 Fisher-Yates 洗牌生成 `shuffleOrder`，并将 `startIndex` 固定置于首位（`shuffleCursor = 0`）。
     - `PlaybackQueue setMode(PlaybackMode newMode, {Random? random})`：
       - 切入 `shuffle` 时以当前 `currentIndex` 为首位生成新洗牌序。
     - `PlaybackQueue? next({required bool isAutoComplete, Random? random})`：
       - 队列为空返回 `null`。
       - `isAutoComplete == true`：
         - `repeatOne`：保持当前曲目不变（由播放控制器重新从头播放）。
         - `sequence`：若当前已是最后一首，返回 `null`（自动停止）；否则切到 `currentIndex + 1`。
         - `repeatAll`：`(currentIndex + 1) % tracks.length`。
         - `shuffle`：若 `shuffleCursor + 1 < shuffleOrder.length`，光标 +1；若到达洗牌末尾，重新洗牌并从 0 开始（当 `tracks.length > 1` 时尽量避免首尾连播同一首）。
       - `isAutoComplete == false`（用户手动点下一首）：
         - `sequence` / `repeatAll` / `repeatOne`：`(currentIndex + 1) % tracks.length`。
         - `shuffle`：按 `shuffleOrder` 前进一位，到头后重新洗牌从 0 开始。
     - `PlaybackQueue? previous({Random? random})`：
       - 队列为空返回 `null`。
       - `shuffle`：严格按 `shuffleOrder` 回溯上一位（若 `shuffleCursor > 0` 则减 1，若在 0 则环绕到 `shuffleOrder.length - 1`），**绝不重新随机**。
       - 其余模式：`(currentIndex - 1 + tracks.length) % tracks.length`。
     - `PlaybackQueue reconcileWithLibrary(List<Track> updatedTracks, {Random? random})`：
       - 曲库重扫或移除根目录后，用最新 `Track` 元数据刷新队列中仍存在的曲目、剔除已删除曲目，并保持正在播放的 `currentTrack`（若仍存在）索引与洗牌光标一致。
3. `lib/domain/models/playback_preferences.dart`：
   - 不可变偏好模型：`lastTrackId: String?`、`volume: double`（`0.0 ~ 1.0`，默认 `0.8`）、`isMuted: bool`（默认 `false`）、`mode: PlaybackMode`（默认 `PlaybackMode.repeatAll`）。
4. `lib/domain/repositories/settings_repository.dart`：
   - 抽象接口 `SettingsRepository`：
     - `Future<PlaybackPreferences> loadPlaybackPreferences()`
     - `Future<void> savePlaybackPreferences(PlaybackPreferences preferences)`

### 2.2 Data 层（偏好持久化）
1. `lib/data/storage/settings_repository_impl.dart`：
   - 基于 `shared_preferences` 实现 `SettingsRepository`（支持构造函数注入 `Future<SharedPreferences> Function()?` 工厂以便单元测试），存储 `lastTrackId`、`volume`、`isMuted`、`mode`。

### 2.3 Service 层（`media_kit` 封装）
1. `lib/services/audio/audio_player_service.dart`：
   - 定义抽象接口 `AudioPlayerService`（方便单元测试与 Widget 测试注入 Fake 实现，避免无头测试依赖原生 `libmpv`）：
     - `Stream<Duration> get positionStream`
     - `Stream<Duration> get durationStream`
     - `Stream<bool> get playingStream`
     - `Stream<bool> get completedStream`
     - `Stream<double> get volumeStream`（统一归一化到 `0.0 ~ 1.0`）
     - `Stream<String> get errorStream`
     - `Future<void> open(String filePath, {bool play = true})`
     - `Future<void> play()`
     - `Future<void> pause()`
     - `Future<void> playOrPause()`
     - `Future<void> seek(Duration position)`
     - `Future<void> setVolume(double volume)`（内部 clamp 到 `0.0 ~ 1.0`）
     - `Future<void> stop()`
     - `Future<void> dispose()`
   - 在同文件或配套文件 `lib/services/audio/media_kit_audio_player_service.dart` 实现 `MediaKitAudioPlayerService`：
     - 封装 `media_kit` 的 `Player`，通过 `Media(filePath)` 打开本地音频文件（正确兼容 Windows 中文路径）；
     - 映射 `player.stream.volume`（`0 ~ 100`）与对外接口（`0.0 ~ 1.0`）；
     - 转发 `position`、`duration`、`playing`、`completed`、`error` 流，并在 `dispose()` 时安全释放资源。

### 2.4 Presentation 层（状态管理与完整底部播放控制栏）
1. `lib/presentation/providers/playback_provider.dart`：
   - `audioPlayerServiceProvider`：`Provider<AudioPlayerService>`（默认创建 `MediaKitAudioPlayerService()`，`ref.onDispose` 释放）。
   - `settingsRepositoryProvider`：`Provider<SettingsRepository>`（默认创建 `SettingsRepositoryImpl()`）。
   - `playbackProvider`：`NotifierProvider<PlaybackNotifier, PlaybackState>`：
     - `PlaybackState` 包含：`queue: PlaybackQueue`、`position: Duration`、`duration: Duration`、`isPlaying: bool`、`volume: double`、`isMuted: bool`、`errorMessage: String?`（并提供便捷 getter `currentTrack`、`mode`）。
     - 初始化时加载 `PlaybackPreferences` 并应用音量/静音/播放模式；当 `libraryProvider` 曲库加载完成且当前尚未播放时，若 `lastTrackId` 命中曲库中的曲目，则恢复为当前队列/预选曲目（显示封面与歌名但不自动发声，点击播放即可开播）。
     - 提供动作方法：
       - `playTrack(Track track, {List<Track>? queue})`：设置队列并打开播放，若文件不存在返回友好错误提示而不崩溃；同时持久化 `lastTrackId`。
       - `togglePlayPause()`：若已打开当前曲目则切换播放/暂停；若处于“启动恢复上次曲目尚未 open”状态，则执行 `open(currentTrack.filePath, play: true)`；若无当前曲目但曲库非空，则从曲库首曲开始播放。
       - `next()` / `previous()`：按队列切换并打开播放。
       - `seek(Duration position)`：跳转进度（clamp 到 `[0, duration]`）。
       - `cycleMode()`：切换播放模式并持久化。
       - `setVolume(double volume)` / `toggleMute()`：调节音量或静音（静音恢复时回到之前非零音量）并持久化。
     - 监听 `completedStream`：当收到 `true` 时按 `PlaybackMode` 自动执行单曲循环（`seek(Duration.zero)` + `play()`）或自动下一首（`sequence` 末曲自动停播）。
     - 监听 `libraryProvider` 变化：自动调用 `reconcileWithLibrary` 保持队列同步。
2. 新建 `lib/presentation/widgets/playback_bar.dart`，并在 `lib/presentation/shell/app_shell.dart` 替换原 `_PlaybackPlaceholder`：
   - 毛玻璃风格底部控制栏，响应式适配宽屏（`1180x740`、`920x620`）与窄屏（`390x844`），**严禁任何尺寸溢出**：
     - 曲目信息区：专辑封面缩略图（或默认唱片图标）+ 歌名 + 歌手 + 格式徽章（如 `FLAC`）。
     - 播放控制区：模式切换按钮（对应图标与 tooltip）+ 上一首 + 播放/暂停主按钮 + 下一首。
     - 进度区：已播放时长 + 可拖拽 `Slider`（拖拽中本地预览不抖动，松手触发 `seek`）+ 总时长。
     - 音量区（宽屏显示）：静音按钮 + 音量滑块。
     - 若存在播放错误，简洁展示可读提示并可自动在下次正常播放时清除。
3. 更新 `lib/presentation/pages/library_page.dart`：
   - 点击曲目项时调用 `playbackProvider.notifier.playTrack(track, queue: tracks)` 直接播放，同时更新选中态；
   - 当前正在播放的曲目在列表项中给出清晰视觉高亮与播放中/已暂停状态指示（例如动态音符/音量图标）。

### 2.5 测试与静态检查
1. 单元测试（`test/unit/`）：
   - `test/unit/playback_queue_test.dart`：覆盖 `sequence`（含自动完播末曲停止与手动循环）、`repeatAll`、`repeatOne`、`shuffle`（固定种子验证 Fisher-Yates 洗牌、当前曲置顶、上一首严格回溯）、`reconcileWithLibrary`（更新元数据、删除非当前曲、删除当前曲）。
   - `test/unit/playback_notifier_test.dart`：基于 `FakeAudioPlayerService` 与内存 `FakeSettingsRepository`，覆盖：
     - 启动偏好加载与上次曲目恢复（不自动放音，点击播放才 `open`）；
     - 播放/暂停/切歌/Seek/音量与静音恢复/模式循环持久化；
     - 自动完播触发单曲循环、顺序末曲停播与列表循环；
     - 播放错误状态上报与恢复。
2. Widget 测试（`test/widget/app_smoke_test.dart`）：
   - 在 `ProviderScope(overrides: [...])` 中注入内存 `FakeAudioPlayerService`、`FakeSettingsRepository` 与 `FakeLibraryRepository`，不依赖真实磁盘与 `libmpv`。
   - 保留既有三尺寸空态与曲库浏览测试，并新增“点击曲目播放 → 底栏显示曲目与切换播放/暂停/下一首/循环模式”的交互测试（覆盖宽屏与窄屏）。
3. 命令验证：
   - `flutter analyze`：0 issues。
   - `flutter test`：全部通过。
   - `flutter build windows --debug`：成功编译。

## 3. 范围限制
- 本任务聚焦音频播放引擎与基础底部播放栏，**不要提前实现壁纸导入、四层壁纸合成、LRC 解析或沉浸式歌词页**（分别留待 `T004 ~ T006`）。
- 严格遵守 `AGENTS.md` 硬性约束：`lib/domain/` 禁止依赖 Flutter UI 或 `media_kit`；禁止硬编码任何本机绝对路径；禁止修改 `AGENTS.md`、`docs/`、`scripts/`。

## 4. 验收标准
- `lib/domain/` 无任何 Flutter UI / `media_kit` 导入。
- `flutter analyze` 0 issues。
- `flutter test` 全部通过。
- `flutter build windows --debug` 成功生成 Windows 可执行文件。
