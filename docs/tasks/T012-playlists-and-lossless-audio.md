# T012 — 无损音质播放引擎重构（消除杂音）+ 本地歌单排序与播放

- **阶段**：阶段 4（高保真播放引擎与歌单管理）
- **前置条件**：`T011` 已验收完成
- **执行方**：Codex
- **验收方**：架构师（Antigravity）

## 1. 任务目标
一次性解决用户的两项核心需求：
1. **消除播放杂音并升级为真正的无损高保真播放管线**：基于实机 `libmpv-2.dll` 频谱与波形实测定位的 4 项根因（默认 `libswresample` 32-tap 重采样在 44.1→48kHz 时产生 `-64 dB` 高频混叠杂音；DSP/EQ 正向增益缺乏动态余量导致 `> 0 dBFS` 硬削波爆音；`media_kit` 默认 `cache=yes`/`audio-buffer=0.2` 导致本地文件报错与蓝牙耳机缓冲欠载杂音；缺少可选 WASAPI 独占直通），全面优化音频播放参数、64 位双精度 EQ 与自动防削波余量控制。
2. **新增本地歌单管理、歌单排序与歌单播放功能**：支持创建/重命名/删除本地歌单、从曲库单曲或批量加入歌单、歌单内「手动拖拽/上下移排序 + 6 维度字段升降序排序」、以及一键按歌单当前顺序播放或随机播放整个歌单队列（严格坚持纯本地、零联网）。

---

## 2. 具体要求

### 2.1 无损音质与零杂音播放引擎重构

#### A. 纯 Dart DSP 模型与防削波余量计算
1. 更新 `lib/domain/models/audio_effect_config.dart`：
   - 新增字段：`exclusiveAudioMode: bool`（默认 `false`，用于可选 Windows WASAPI 独占直通模式）。
   - 向后兼容旧 JSON（缺失时默认 `false`），同步更新 `copyWith`、`toJson`、`fromJson`、`==`、`hashCode`、`AudioEffectConfig.forPreset`。
2. 更新 `lib/core/utils/audio_filter_builder.dart`：
   - **64 位双精度浮点滤镜链**：当需要启用 `lavfi=[equalizer=...]` 时，前置格式从 `format=format=floatp` 升级为 **`format=format=doublep`**（已在实机 `libmpv-2.dll` 验证零报错且显著降低低频双二阶量化底噪），单声道时输出 `format=format=doublep:channels=mono,lavfi=[...]`。
   - **自动防削波动态余量函数**：新增纯 Dart 函数 `double computeDspHeadroomDb(AudioEffectConfig config)`：
     - 若 `!config.enabled`，返回 `0.0`（保证原声直出 100% 透明不衰减）。
     - 统计 `buildMpvAudioFilterGraph` 中实际生效的所有正向增益（含 5 段 EQ 与声场近似微调）：若不存在正向增益，返回 `0.0`；
     - 若存在正向增益，计算相邻频段叠加后的峰值余量：取最大单个正增益 `maxGain` 加上次大相关正增益的 35% 重叠补偿，再加 `1.0 dB` 采样间峰值（ISP）保护余量，结果钳位在 `0.0 .. 14.0` dB（例如 `bassBoost` `+3.0 / +1.5` 约返回 `4.5 dB` 衰减，已在实机 FLAC 上实测将削波采样从 `2177` 降至 `0`！）。

#### B. `AudioPlayerService` 与 `MediaKitAudioPlayerService` 音频管线升级
1. 更新 `lib/services/audio/audio_player_service.dart`（并同步更新 `test/support/playback_fakes.dart` 中的 `FakeAudioPlayerService`）：
   - 新增方法：
     - `Future<void> setDspHeadroom(double headroomDb);`
     - `Future<void> setExclusiveAudio(bool enabled);`
2. 更新 `lib/services/audio/media_kit_audio_player_service.dart`：
   - 在 `_initialize()` 中，于 `vid=no`、`audio-display=no` 之外，显式下发以下经实机验证的无损/零杂音参数（每项容错，兼容不同平台 `libmpv`）：
     - `cache = no`、`cache-on-disk = no`（消除本地文件 `[lavf] error: Failed to create file cache.` 与磁盘 I/O 抖动）；
     - `audio-swresample-o = filter_size=128,phase_shift=12,cutoff=0.97,kaiser_beta=12,linear_interp=1,dither_method=triangular_hp`（实测 44.1→48kHz SINAD 提升 `+25.5 dB`，消除 `-64 dB` 混叠杂音）；
     - `audio-buffer = 0.5`（从 200ms 扩充到 500ms 软缓冲，消除蓝牙 TWS / UI 渲染导致的微卡顿爆音）；
     - `audio-pitch-correction = no`（确保 `scaletempo2` 绝不介入破坏相位）；
     - `gapless-audio = yes`（无损无缝衔接）；
     - `audio-stream-silence = yes`（防止蓝牙 A2DP / 外置 DAC 在切歌与暂停时休眠唤醒产生“噗”声杂音）；
     - `volume-max = 100`（严禁软件增益超过 100% 导致削波）。
   - **精准软件余量衰减与音量解耦**：
     - 在 `MediaKitAudioPlayerService` 内维护 `_userVolume`（默认 `0.8`，范围 `0.0..1.0`）与 `_dspHeadroomDb`（默认 `0.0`，范围 `0.0..14.0`）；
     - 辅助方法 `_effectiveMpvVolume()` 按 `mpv` 立方音量曲线计算：`(_userVolume.clamp(0.0, 1.0) * 100.0) * math.pow(10.0, -_dspHeadroomDb / 60.0)`（经实机验证：`-4.5 dB` 精确对应 `vol = 84.14`，峰值精确衰减 `-4.50 dB` 且零削波！）；
     - `setVolume(volume)` 更新 `_userVolume` 并下发 `_effectiveMpvVolume()`；`setDspHeadroom(headroomDb)` 更新 `_dspHeadroomDb` 并实时重算下发 `_effectiveMpvVolume()`；
     - `volumeStream` 反向还原（或发出 `_userVolume`）避免应用防削波余量时导致 UI 音量条自己跳动！
   - `setReplayGain(bool enabled)`：同步下发 `replaygain-clip = no`、`replaygain-preamp = 0`、`replaygain-fallback = -3`、`replaygain = enabled ? 'track' : 'no'`。
   - `setExclusiveAudio(bool enabled)`：仅在 `Platform.isWindows` 时尝试设置 `audio-exclusive = enabled ? 'yes' : 'no'`（非 Windows 安全 no-op；若设备不支持独占导致错误，安全回退为 `no` 绝不崩溃）。
3. 更新 `lib/presentation/providers/audio_effect_provider.dart`：
   - `_apply(AudioEffectConfig config)` 除下发 `setAudioFilter` 与 `setReplayGain` 外，同步下发：
     - `await audio.setDspHeadroom(computeDspHeadroomDb(config));`
     - `await audio.setExclusiveAudio(config.exclusiveAudioMode);`
   - 新增 `Future<void> setExclusiveAudioMode(bool value)`。
4. 更新 `lib/presentation/pages/settings_page.dart`（「声音修饰润色 · Audio DSP」卡片）：
   - 在顶部清晰展示当前音频管线信息微标：如「128-tap 高精度重采样 · 自动防削波余量 -X.X dB（原声直出零滤波）」；
   - 新增 `SwitchListTile`（key: `const ValueKey('audio-exclusive-mode')`）：
     - 标题：`WASAPI 独占直通输出（Bit-Perfect 无损）`
     - 副标题：`仅 Windows 有线耳机/DAC 推荐开启：绕过系统混音器以原始采样率直出，开启期间其他软件将静音`
     - 仅桌面端（或 Windows）可切换，移动端优雅禁用提示。

---

### 2.2 本地歌单管理、歌单排序与歌单播放功能

#### A. 纯 Dart Domain 层（严禁依赖 Flutter UI / `media_kit` / `window_manager`）
1. 新建 `lib/domain/models/playlist.dart`：
   - 定义 `Playlist` 不可变模型：
     - `id: String`
     - `name: String`
     - `trackIds: List<String>`（`List.unmodifiable`，去重保序）
     - `createdAtMs: int`
     - `updatedAtMs: int`
     - `useCustomOrder: bool`（默认 `true`：使用 `trackIds` 的手动自定义顺序；为 `false` 时按 `sortConfig` 对歌单内曲目排序）
     - `sortConfig: LibrarySortConfig`（默认 `LibrarySortConfig.defaults`）
   - 提供 `copyWith`、`toJson`、`fromJson`（向后容错缺失字段）、`==`、`hashCode`。
   - 定义 `PlaylistListSortField` 枚举：`updatedAt('最近更新')`、`createdAt('创建时间')`、`name('歌单名称')`、`trackCount('曲目数量')`。
   - 提供纯 Dart 辅助函数：
     - `List<Track> resolvePlaylistTracks(Playlist playlist, Map<String, Track> tracksById)`：按 `playlist.trackIds` 过滤出曲库中仍然存在的有效曲目；若 `playlist.useCustomOrder == true` 保持手动顺序，否则复用 `filterAndSortTracks(..., sort: playlist.sortConfig)` 按指定字段与升降序返回！
     - `List<Playlist> sortPlaylists(List<Playlist> playlists, PlaylistListSortField field, {bool ascending = false})`：对歌单列表本身进行稳定排序。
2. 新建 `lib/domain/repositories/playlist_repository.dart`：
   - `abstract interface class PlaylistRepository`：
     - `Future<List<Playlist>> loadPlaylists();`
     - `Future<void> savePlaylists(List<Playlist> playlists);`

#### B. Data 层持久化
1. 新建 `lib/data/storage/playlist_repository_impl.dart`：
   - 复用 `LocalJsonStore`，原子读写应用数据目录下的 `playlists.json`（格式：`{"schemaVersion": 1, "playlists": [...]}`），缺失或损坏时安全返回空列表。

#### C. Provider 状态管理
1. 新建 `lib/presentation/providers/playlist_provider.dart`：
   - `playlistRepositoryProvider`、`playlistProvider`（`NotifierProvider<PlaylistNotifier, PlaylistState>`）。
   - `PlaylistState` 包含：
     - `playlists: List<Playlist>`
     - `selectedPlaylistId: String?`
     - `listSortField: PlaylistListSortField`（默认 `updatedAt`）
     - `listSortAscending: bool`（默认 `false`）
     - `isLoading: bool`
     - `errorMessage: String?`
   - `PlaylistNotifier` 支持完整操作并串行持久化（防止并发写覆盖）：
     - `createPlaylist(String name, {Iterable<String> initialTrackIds = const []})`（裁剪空白，空名称拒绝或回退提示；自动选中新建歌单并返回新 `Playlist`）；
     - `renamePlaylist(String playlistId, String newName)`；
     - `deletePlaylist(String playlistId)`；
     - `selectPlaylist(String? playlistId)`；
     - `setListSort(PlaylistListSortField field, {bool? ascending})`；
     - `addTracksToPlaylist(String playlistId, Iterable<String> trackIds)`（去重追加，更新 `updatedAtMs`）；
     - `removeTrackFromPlaylist(String playlistId, String trackId)`；
     - `setPlaylistUseCustomOrder(String playlistId, bool custom)`；
     - `setPlaylistSortField(String playlistId, LibrarySortField field)`（自动将 `useCustomOrder` 置为 `false` 并持久化）；
     - `togglePlaylistSortDirection(String playlistId)`（若当前在手动顺序则切到字段排序并翻转方向，否则翻转 `ascending`）；
     - `reorderPlaylistTrack(String playlistId, int oldIndex, int newIndex)`（仅针对当前有效曲目重排并写回 `trackIds`，`useCustomOrder = true`，保留不可见/离线 ID 相对安全处理）；
     - `movePlaylistTrack(String playlistId, String trackId, int delta)`（上移 `-1` / 下移 `+1`，方便非拖拽操作与测试）；
     - `applyCurrentSortAsCustomOrder(String playlistId, Map<String, Track> tracksById)`（一键将当前字段排序结果固化为手动顺序）。
2. 更新 `lib/presentation/providers/playback_provider.dart`：
   - 新增方法 `Future<void> playQueue(List<Track> tracks, {int startIndex = 0, PlaybackMode? mode})`：
     - 若 `tracks.isEmpty` 直接安全返回；
     - 可选切换播放模式（例如歌单页点击「随机播放歌单」时自动切换为 `PlaybackMode.shuffle` 并持久保存）；
     - 将完整歌单排序后的 `tracks` 设为播放队列并从 `startIndex` 立即播放！

#### D. UI 页面与曲库入口集成
1. 在 `lib/presentation/widgets/ace_icons.dart` 新增细线矢量图标：`AceIconType.playlist`（歌单图标）和 `AceIconType.addToPlaylist`（加入歌单图标）。
2. 更新 `lib/presentation/shell/app_shell.dart`：
   - 导航栏新增「歌单」页签（位于「文件夹」与「歌词」之间，顺序：`['全部音乐', '文件夹', '歌单', '歌词', '壁纸设置', '音效与设置']`，紧凑底栏标签：`['音乐', '文件夹', '歌单', '歌词', '壁纸', '设置']`）。
   - **重要**：同步检查所有引用 `_select(2)`（打开歌词页）的地方（例如 `PlaybackBar(onOpenLyrics: ...)`）已正确更新为歌词页的新索引 `3`！
3. 新建 `lib/presentation/pages/playlists_page.dart`（沿用 Rhine × Folia 视觉，确保在 `1180×740`、`920×620`、`390×844` 下零溢出）：
   - **歌单管理区**：
     - 顶部「新建歌单」按钮（key: `const ValueKey('playlist-create-button')`，弹窗输入歌单名称确认创建）+ 歌单列表排序下拉（`最近更新 / 创建时间 / 歌单名称 / 曲目数量`）；
     - 每个歌单项显示歌单名、有效曲目数，提供快捷「播放」、「重命名」、「删除」（带确认框）操作；
     - 空歌单引导态：「创建你的第一个本地歌单」。
   - **歌单详情与排序播放区**（选中某歌单后展示）：
     - 标题栏：歌单名称 + 曲目统计 + **「播放歌单」**按钮（key: `const ValueKey('playlist-play-all')`，按当前歌单排序顺序从第 1 首播放整个歌单）+ **「随机播放」**按钮（key: `const ValueKey('playlist-play-shuffle')`，以随机模式播放该歌单）；
     - **歌单排序工具栏**：
       - 模式切换：`手动顺序`（key: `const ValueKey('playlist-order-custom')`）vs 字段排序下拉（key: `const ValueKey('playlist-sort-field')`，支持全部 6 个 `LibrarySortField`）+ 升/降序按钮（key: `const ValueKey('playlist-sort-direction')`）；
       - 在字段排序状态下提供「固化为手动顺序」小按钮（方便按歌手/歌名排好后继续微调）；
     - **歌单曲目列表**：
       - 当 `useCustomOrder == true` 时支持手动重排（`ReorderableListView` 拖拽手柄 + 每行紧凑的上移/下移按钮，便于鼠标与测试操作）；
       - 点击任意曲目行调用 `playback.playQueue(orderedTracks, startIndex: index)`，确保切歌严格沿当前歌单排序后的顺序前进/后退；
       - 每行提供「移出歌单」按钮（只移出歌单，不删本地文件，也不影响全部音乐曲库）。
4. 更新 `lib/presentation/pages/library_page.dart`：
   - 在批量管理栏新增「加入歌单」按钮（key: `const ValueKey('library-add-to-playlist')`），点击弹出歌单选择对话框（列出已有歌单，也支持在弹窗内直接输入名称新建歌单并立刻把所选曲目加入）；
   - 在单曲行尾部（非批量模式时）增加一个紧凑的「加入歌单」小图标按钮（`AceIconButton(icon: AceIconType.addToPlaylist, tooltip: '加入歌单')`），点击弹出同一对话框将单曲加入指定歌单。

---

### 2.3 测试与静态检查
1. 单元测试：
   - 更新 `test/unit/audio_effect_test.dart` 与 `test/unit/audio_effect_notifier_test.dart`：
     - 验证 `buildMpvAudioFilterGraph` 输出 `format=format=doublep,lavfi=[...]`；
     - 验证 `computeDspHeadroomDb`：原声直出返回 `0.0`，纯衰减 EQ 返回 `0.0`，`bassBoost` / `acgBright` / 自定义高增益返回合理正余量且不超过 `14.0` dB；
     - 验证 `exclusiveAudioMode` JSON 往返与旧 JSON 向后兼容，及 `AudioEffectNotifier` 正确下发 `setDspHeadroom` 与 `setExclusiveAudio`。
   - 新增 `test/unit/playlist_test.dart`：
     - 验证 `Playlist` JSON 序列化/反序列化与去重保序；
     - 验证 `resolvePlaylistTracks`（手动顺序 vs 6 维字段升降序、自动过滤已删除曲目）；
     - 验证 `PlaylistNotifier` 创建/重命名/删除、加歌去重、移出歌曲、上移/下移/拖拽重排、固化排序为手动顺序、持久化往返与歌单列表排序。
2. Widget 测试：
   - 新增 `test/widget/playlists_page_test.dart`：
     - 验证从曲库把曲目添加到新建歌单 -> 切到「歌单」页 -> 切换排序（字段升降序 + 手动上移/下移）-> 点击「播放歌单」与「随机播放」验证播放队列顺序与模式完全一致 -> 移出歌曲/删除歌单；
     - 验证宽屏 `1180×740`、中屏 `920×620`、窄屏 `390×844` 均零溢出。
   - 同步维护已有 Widget 测试中因导航新增「歌单」页签（例如歌词索引变化）而受影响的用例，确保全量测试 100% 通过。
3. 必跑验证命令：
   - `dart format --output=none --set-exit-if-changed lib/ test/`
   - `flutter analyze`（0 issues）
   - `flutter test`（全部通过）
   - `flutter build windows --debug`（验证 Windows 编译通过）

## 3. 范围限制
- **严禁加入任何登录、联网、在线歌单同步、推荐或在线搜索功能**。
- `lib/domain/` 严禁引入 Flutter UI、`media_kit` 或 `window_manager` 依赖。
- 禁止修改 `AGENTS.md`、`docs/`、`scripts/`。

## 4. 验收标准
- `lib/domain/` 纯净无违禁依赖。
- `flutter analyze` 0 issues。
- `flutter test` 全部通过。
- `flutter build windows --debug` 成功编译。
