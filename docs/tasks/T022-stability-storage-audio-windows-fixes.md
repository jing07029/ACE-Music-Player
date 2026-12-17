# T022 — 核心稳定性修复（存储安全、音频竞态与设备刷新、队列、Windows 多屏与能力门控）

## 1. 背景与目标
基于 `T021` 全项目审计报告，本任务单负责修复**存储持久化、音频引擎、播放队列与 Windows 原生窗口**相关的 12 项高优先级 Bug（对应 `P0-01`、`P1-01`、`P1-02`、`P1-03`、`P1-05`、`P1-07`、`P2-01`、`P2-02`、`P2-03`、`P2-04`、`P2-05`、`P2-07` 及 `P2-14` 应用侧缓解），并配套完整的单元测试/Widget 测试回归验证。

> 严格遵循 `AGENTS.md`：只修改与下述 12 项直接相关的文件；不改变既定产品定位（纯本地离线无损播放器）。

---

## 2. 详细需求与验收标准

### 2.1 `[P0-01]` & `[P2-05]` 持久化防误覆盖 + 唯一临时文件原子写入
- 涉及文件：
  - `lib/data/storage/local_json_store.dart`
  - `lib/data/storage/playlist_repository_impl.dart`
  - `lib/data/storage/library_repository_impl.dart`
  - `lib/presentation/providers/playlist_provider.dart`
  - `lib/presentation/providers/library_provider.dart`
  - 对应展示页（`lib/presentation/pages/playlists_page.dart`、`lib/presentation/pages/library_page.dart`）
- 修复要求：
  1. **`LocalJsonStore.read()`**：
     - 文件确实不存在（`PathNotFoundException` 或 `!await file.exists()`）时正常返回 `null`。
     - 若文件已存在但发生 I/O 读取异常（其他 `FileSystemException`）或 JSON 格式损坏 / 根节点不是 `Map<String, dynamic>`（`FormatException`），**严禁静默返回 `null`**，改为抛出带清晰原因的自定义异常 `LocalJsonReadException`（保留 `filePath` 和 `cause`）。
  2. **`LocalJsonStore.write()`（解决 P2-05）**：
     - 每次写入生成唯一的临时文件名，例如 `'$filePath.$pid.${DateTime.now().microsecondsSinceEpoch}.${_tempSequence++}.tmp'`，防止多实例并发写入竞争同一个 `.tmp` 文件。
  3. **`PlaylistRepositoryImpl` & `LibraryRepositoryImpl`**：
     - `loadPlaylists()` 与 `loadIndex()` 不吞掉 `LocalJsonReadException`（文件不存在时仍返回空列表 / 空 `LibraryIndex()`；文件存在但读失败或结构解析失败时向上抛出异常）。
  4. **`PlaylistNotifier` & `LibraryNotifier` 保护与重试**：
     - 状态中增加 `bool loadFailed`（默认 `false`）。
     - 若初始化加载抛错，`loadFailed = true`，同时保留清晰 `errorMessage`（提示未覆盖原磁盘文件，可点击重试）。
     - 当 `loadFailed == true` 时，**阻止任何会基于空内存状态覆盖原文件的写入操作**（如 `createPlaylist` / `renamePlaylist` / `deletePlaylist` / `addTracksToPlaylist` / `addDirectory` / `addDirectories` / `rescanAll` / `removeDirectory` / `removeSelectedTracks` / `updateTrackCustomLyric`），保留原磁盘文件不被覆盖，并提示用户先重试加载。
     - 提供 `retryLoad()` 方法，重试成功后清零 `loadFailed` 并恢复全部功能；在歌单页与曲库页出错提示处提供便捷的「重试加载」按钮（仅在 `loadFailed` 时显示）。

### 2.2 `[P1-05]` 永久删除文件失败时不得隐身，并向用户汇报失败明细
- 涉及文件：
  - `lib/data/storage/library_repository_impl.dart`
  - `lib/presentation/providers/library_provider.dart`
  - `lib/presentation/pages/library_page.dart`（如已有 `errorMessage` 展示条，可复用）
- 修复要求：
  1. `LibraryRepositoryImpl.removeTracks(trackIds, deleteFiles: true)` 中，若 `file.delete()` 抛出异常：
     - 记录到 `deletionErrors[track.filePath]`；
     - **不要**把该文件加入 `excludedFilePaths`；
     - **不要**把该曲目从 `tracks` 中移除（仅移除真正删除成功或文件已不存在的曲目）。
  2. `LibraryNotifier.removeSelectedTracks(deleteFiles: true)` 完成后，若底层仓库存在 `deletionErrors`（可用类型判断或给接口/实现加安全读取），将失败数量与文件名摘要写入 `state.errorMessage`（例如：`部分文件删除失败（2 项，文件可能正被占用或无权限）：xxx.flac、yyy.mp3`），保留失败曲目在曲库中供重试，同时仍退出已成功项的选中状态。

### 2.3 `[P2-07]` 封面缓存原子写入与空文件校验
- 涉及文件：`lib/data/scanner/cover_cache_manager.dart`
- 修复要求：
  1. 复用已存在的缓存文件前，检查其字节长度 `await file.length() > 0`（0 字节残缺文件视为无效并重写）。
  2. 写入新封面时先写入同目录唯一临时文件（`flush: true`），再原子 `rename` 到目标哈希路径，并在 `finally` 中清理残留临时文件。

### 2.4 `[P1-01]` 播放完成事件代次校验（防止旧曲 EOF 跳过新曲）
- 涉及文件：`lib/presentation/providers/playback_provider.dart`
- 修复要求：
  1. 在 `PlaybackNotifier` 中维护单调递增的 `_playGeneration`（每次 `_open(...)` 切歌、停止清空队列、`stop` 时递增）。
  2. `completedStream` 收到 `true` 时捕获当前 `final generation = _playGeneration;`；在 `_run(...)` 异步队列真正执行前再次校验 `if (!ref.mounted || !_opened || generation != _playGeneration) return;`。
  3. 仅当事件属于当前正在播放的这一次打开时才执行单曲循环或切下一首。

### 2.5 `[P2-01]` 拖动进度条时切歌取消旧手势，防止松手跳转新曲
- 涉及文件：
  - `lib/presentation/widgets/precision_bar.dart`
  - `lib/presentation/widgets/playback_bar.dart`
  - `lib/presentation/pages/pure_listening_page.dart`
  - `lib/presentation/providers/playback_provider.dart`
- 修复要求：
  1. `PlaybackNotifier.seek(Duration position, {String? expectedTrackId})` 支持可选 `expectedTrackId`，若在排队执行时 `state.currentTrack?.id != expectedTrackId`，直接丢弃本次 seek。
  2. `PlaybackBar` 与 `PureListeningPage` 在进度条拖动开始时记录 `_scrubTrackId = track.id`；当曲目变化时立即清除 `_scrubTrackId` 与预览值；`onChangeEnd` 仅在 `_scrubTrackId == currentTrack?.id` 时提交 `seek(..., expectedTrackId: scrubTrackId)`。
  3. `PrecisionBar` 增加可选 `Object? gestureScope`（或在 `didUpdateWidget` 中当 `enabled` 变为 `false` 或 `gestureScope` 变化时立刻重置 `_dragging` 与 `_dragValue`），防止旧手势在切歌后继续触发 `onChangeEnd`。

### 2.6 `[P2-02]` 随机播放跨轮后「上一首」回到真实刚听过的曲目
- 涉及文件：`lib/domain/models/playback_queue.dart`
- 修复要求：
  1. 在 `PlaybackQueue` 中增加不可变的 `List<String> shuffleHistory`（默认空列表，有上限如最多保留最近 100 条），仅记录随机模式下实际往前切换离开的上一首曲目 ID。
  2. `next()` 在随机模式下切到下一首（含跨轮重新洗牌时）将当前曲目 ID 压入 `shuffleHistory`。
  3. `previous()` 在随机模式下优先从 `shuffleHistory` 弹出最近一条仍在当前曲目池中的曲目并定位到它（同时保持 `shuffleOrder` / `shuffleCursor` 与之同步）；仅当历史为空时退回原循环回绕逻辑。
  4. `reconcileWithLibrary` / `withMode` / `jumpTo` 正确清理失效 ID 或重置历史。

### 2.7 `[P2-03]` Windows 显式退出前立即落盘防抖中的音量配置
- 涉及文件：
  - `lib/presentation/providers/playback_provider.dart`
  - `lib/presentation/providers/window_provider.dart`
- 修复要求：
  1. `PlaybackNotifier` 暴露 `Future<void> flushPendingSaves()`：取消 `_volumeSaveTimer`（若有未落盘的音量/静音变更，立即写入 `settingsRepository.savePlaybackPreferences(...)` 并等待 `_pendingSave` 完成）。
  2. `WindowNotifier.forceClose()` 在调用 `_controller.forceClose()` 前，同时触发并等待 `ref.read(playbackProvider.notifier).flushPendingSaves()` 与停播（保留总超时兜底避免卡死退出）。

### 2.8 `[P1-02]` & `[P1-03]` Windows 独占失败状态回滚 + 输出设备变更自动刷新 MixFormat/补偿
- 涉及文件：
  - `lib/presentation/providers/audio_effect_provider.dart`
  - `lib/services/audio/media_kit_audio_player_service.dart`
- 修复要求：
  1. **`[P1-02]` 独占切换失败回滚**：
     - 不要在底层 `audio.setExclusiveAudio(...)` 成功前就让 UI 永久锁死在独占态。
     - 当 `_apply(config)` 开启独占失败抛出异常时：将 `effectiveExclusiveActive` 置为 `false`，如果当前配置开启了 `AudioExclusiveMode.always`，回滚配置为 `AudioExclusiveMode.off`（并持久化该回滚配置或恢复上次成功配置），同时在 `errorMessage` 中明确提示独占开启失败已回退共享模式，确保 EQ 和音量条立即可用且下次启动不会反复报错。
     - 仅在 `setExclusiveAudio(true, ...)` 成功返回后，确认 `effectiveExclusiveActive = true`。
  2. **`[P1-03]` Windows 端点变化刷新**：
     - 当 `audio.audioDevicesStream` 在 Windows 平台发出设备列表变化（与上次列表签名不同）时，不改写用户保存的配置，自动防抖触发一次重新应用 `_apply(state.config)`（含重新调用 `queryEndpointVolume` 刷新新端点的 `mixSampleRate`、`exclusiveCompensationDb`、`exclusiveSystemMuted`）；若用户选定的具体设备已从列表中消失，则自动回退按 `'auto'` 刷新端点参数。

### 2.9 `[P2-14]` 应用侧缓解 `media_kit 1.2.6` 空属性读取原生字符串泄漏
- 涉及文件：`lib/services/audio/media_kit_audio_player_service.dart`
- 修复要求：
  - 跟踪播放器是否处于已打开媒体状态（例如 `_hasActiveMedia`，在 `open` 成功后置 `true`，`stop` 或未加载媒体时为 `false`）。
  - 在 `_refreshSignal()` 中，当 `!_hasActiveMedia` 时跳过对 `audio-params/*` 与 `audio-out-params/*`（以及 `current-ao`）等在空闲期必然返回空的 libmpv 属性的 FFI `getProperty` 查询，直接输出空 `AudioFormatSnapshot()`，显著减少无意义的空返回原生内存分配。

### 2.10 `[P1-07]` 独立平台能力门控 `supportsDesktopMini`（隔离 macOS/Linux 与 Windows）
- 涉及文件：
  - `lib/core/platform/platform_service.dart`
  - `lib/presentation/providers/window_provider.dart`
  - `lib/presentation/shell/app_shell.dart`
  - `lib/presentation/widgets/desktop_title_bar.dart`
  - `lib/presentation/pages/settings_page.dart`
- 修复要求：
  1. 在 `PlatformService` 增加 `static bool get supportsDesktopMini => Platform.isWindows;`；在 `DesktopWindowController` 增加 `bool get supportsDesktopMini;`（`NativeDesktopWindowController` 返回 `PlatformService.supportsDesktopMini`；测试 Fake 保持兼容，默认与 `isDesktop` 一致或显式覆写）。
  2. 所有桌面悬浮窗入口按钮、设置页的「桌面悬浮窗」选项、以及 `WindowNotifier.minimize()` / `enterDesktopMiniMode()` 均改为以 `supportsDesktopMini` 门控；不支持悬浮窗的桌面平台（如 macOS）执行常规系统最小化，绝不将普通窗口内容替换成迷你界面。

### 2.11 `[P2-04]` Windows 退出悬浮窗时钳制主窗矩形到目标显示器工作区
- 涉及文件：`windows/runner/flutter_window.cpp`
- 修复要求：
  - 在 `exitDesktopMiniMode` 恢复 `saved_rect_` 前，新增辅助函数 `ClampMainRectToMonitorWorkArea(RECT& rect, HWND hwnd)`：
    - 使用 `MonitorFromRect(&rect, MONITOR_DEFAULTTONEAREST)` 获取目标显示器 `MONITORINFO.rcWork`；
    - 确保恢复宽度/高度不超过 `rcWork` 宽高；
    - 确保 `rect.top >= work.top` 且标题栏顶部安全可见（`rect.top <= work.bottom - minVisibleTitleHeight`），且水平方向保证窗口大部分（至少标题栏可抓区域）留在 `work.left .. work.right` 内；
    - 若原 `saved_rect_` 尺寸无效则按居中默认逻辑重建；同步更新 `placement.rcNormalPosition`。

---

## 3. 测试与验证要求
1. 新增/更新针对性单元测试与 Widget 测试：
   - `P0-01` & `P2-05`：已有 `playlists.json` / `library_index.json` 读取失败（含非法 JSON / 不可读）后阻止覆盖并保留原文件，`retryLoad()` 恢复正常；并发写入不互相踩 `.tmp`。
   - `P1-05`：模拟删除文件抛异常时，失败曲目仍保留在曲库、不进 `excludedFilePaths`、且 `LibraryState.errorMessage` 展示失败提示。
   - `P2-07`：0 字节残留封面会被原子覆盖。
   - `P1-01`：旧曲 `completed` 事件在手动切到下一首之后到达，不会跳到第三首。
   - `P2-01`：拖动进度条中途切歌后松手，不会对新歌触发 `seek`。
   - `P2-02`：随机模式跨轮后立即点「上一首」，准确回到上一轮刚听过的曲目。
   - `P2-03`：调整音量后在防抖时间内调用 `forceClose()`，音量配置已完整写入持久化。
   - `P1-02` & `P1-03`：独占开启失败后回滚 `effectiveExclusiveActive == false` 且解除音量/EQ 锁；Windows 设备列表变更触发端点参数重新查询与刷新。
   - `P1-07`：`supportsDesktopMini == false` 的桌面控制器调用 `minimize()` 走普通最小化而非进入 `isDesktopMiniMode`。
2. 必须运行并通过：
   - `flutter analyze`（0 error / 0 warning）
   - `flutter test`（全部通过）
