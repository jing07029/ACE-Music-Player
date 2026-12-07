# T010 — 修复 `libmpv` 播放失败、本地曲库搜索/排序/批量管理与纯净舞台精简

- **阶段**：阶段 4（稳定性修复与主流曲库管理体验对齐）
- **前置条件**：`4860a6d` 已验收提交
- **执行方**：Codex
- **验收方**：架构师（Antigravity）

## 1. 任务目标
解决用户实机反馈的三项核心问题：
1. **彻底根治 `libmpv` 播放失败**：仅使用 `media_kit_libs_audio` 实际编译支持的 `format=format=floatp` + `lavfi=[equalizer=...]` 与 mpv 原生 `replaygain` 属性，并禁用内嵌封面图片的视频流解码（`vid=no`、`audio-display=no`）；
2. **纯净舞台精简与入口收敛**：去掉纯净全屏/窗口舞台右上角丑陋的黑色底框 `ChoiceChip`，改为轻盈无框极简文本风格切换器；**将「导入 `.lrc` 歌词」入口严格收敛至「歌词」Tab 页**，纯净听歌舞台不再出现导入歌词按钮；
3. **纯本地曲库管理升级（对齐酷狗/网易云基础能力，严守纯本地零联网）**：新增本地实时搜索过滤、多维度排序（支持升/降序与持久化）以及批量勾选管理（全选 / 从曲库移除 / 二次确认删除本地磁盘文件）。

## 2. 具体要求

### 2.1 根治 `libmpv` 播放失败（经实机二进制探针验证）
实测发现 `media_kit_libs_audio` 的 `libmpv-2.dll` 编译配置为 `--disable-filters --enable-filter=equalizer`，**不包含** `extrastereo`、`aecho`、`dynaudnorm` 与 `aresample`，因此发送这些滤镜或缺少 `format=format=floatp` 前缀会立即导致 `Audio filter initialized failed!` 并中断播放！
1. 更新 `lib/core/utils/audio_filter_builder.dart`：
   - **严禁生成** `extrastereo`、`aecho`、`dynaudnorm` 等未编译滤镜！
   - 当 `!config.enabled` 时返回空字符串 `''`（原声直出 Bypass）。
   - 当 `config.enabled` 时：
     - 收集 5 段基础 EQ 增益（`[60, 230, 910, 3600, 14000]` Hz），并将 `stereoWidth` 与 `spatialReverb` 的声场听感雕塑以温和不削波的方式叠加到受支持的参量 `equalizer` 频点上（例如：`stereoWidth < 0.15` 时通过 `format=format=floatp:channels=mono` 切换单声道；`stereoWidth > 1.02` 时适度增强高频空气感 `10000Hz` 与声场通透度 `3200Hz`；`spatialReverb >= 0.02` 时温和提升空间暖感 `160Hz` 与堂音延展 `6500Hz`；总增益安全 clamp 在 `[-12.0, 12.0]` dB）。
     - 若存在任一非零 `equalizer` 频段或需要单声道降混：
       - **必须**以 `format=format=floatp`（单声道时 `format=format=floatp:channels=mono`）作为前置转换，再拼接 `lavfi=[equalizer=f=...:t=q:w=1.41:g=...]`（此精确格式已对真实 `libmpv-2.dll` 实测通过 0 报错！）。
     - 若所有参数均处于中性（无 EQ 增益且非单声道），返回 `''`。
   - 注意：`loudnessNormalization` 不再塞进 `lavfi`（无 `dynaudnorm`），改为通过 mpv 原生属性 `replaygain` 实现！
2. 更新 `lib/services/audio/audio_player_service.dart` 与 `lib/services/audio/media_kit_audio_player_service.dart`（同步更新 `test/support/playback_fakes.dart`）：
   - 在 `AudioPlayerService` 新增 `Future<void> setReplayGain(bool enabled)`。
   - 在 `MediaKitAudioPlayerService` 中：
     - 构造/首次使用前对 `NativePlayer` 设置 `vid = 'no'` 与 `audio-display = 'no'`，彻底防止带内嵌封面的 FLAC/MP3 触发视频解码器报错！
     - `setReplayGain(bool enabled)`：对 `NativePlayer` 设置 `replaygain = enabled ? 'track' : 'no'`（并可设 `replaygain-fallback = '-3'`，均已实机测试 `OK`！）。
     - 对 `errorStream` 做精准过滤：忽略无关的视频解码/显示/封面流非致命日志（如包含 `video` / `vo` / `vd` / `mjpeg` / `attached` 提示），避免音频正常播放时误弹「播放失败」红字；真实音频打开或解码失败仍正常上报。
     - `setAudioFilter` 与 `setReplayGain` 若遇平台异常需捕获并回退 `''`，不得把正常播放直接卡死。
3. 更新 `lib/presentation/providers/audio_effect_provider.dart`：
   - 应用配置时同时下发 `setAudioFilter(buildMpvAudioFilterGraph(config))` 与 `setReplayGain(config.enabled && config.loudnessNormalization)`。

### 2.2 纯净听歌舞台右上角去黑框 & 收敛歌词导入入口
1. 更新 `lib/presentation/pages/pure_listening_page.dart`：
   - **移除纯净听歌舞台中的「导入 `.lrc`」按钮与 `_import` 逻辑**！导入/维护歌词严格只保留在主壳「歌词」Tab 页这一唯一入口。
   - 传给 `SyncedLyricsView` 时将 `onImportLyric` 与 `onManageDirectories` 改为可空回调（在纯净舞台传 `null`），使纯净舞台无歌词时仅安静展示轻量提示（如 `暂无歌词`），不弹出杂乱的导入/管理卡片遮挡壁纸！
   - **彻底去掉右上角丑陋的黑色底框 `ChoiceChip`**：
     - 改为**极简通透文本分段条**（无厚重黑底框！仅轻量透明底 + 细字 `极简壁纸` / `流光歌词` / `黑胶心象`，选中项用纯白加粗 + 底部 1.5px 主题强调色细下划线，悬停微亮），视觉风格对齐 `Rhine-Music-Database` 顶栏！
     - 保留清晰壁纸、自动隐藏控件、全屏切换图标（使用无黑框的透明 `AceIconButton`）；全屏时右上角依然保持零最小化/最大化/关闭按钮、底部零状态栏，静止后自动完全淡出至 `opacity = 0`！
2. 同步更新 `lib/presentation/widgets/synced_lyrics_view.dart`：
   - 将 `onImportLyric` 与 `onManageDirectories` 改为可选可空参数（`VoidCallback?`）；当两者均为 `null`（例如在纯净舞台中）且无歌词时，仅展示极轻盈的无框半透明文字 `暂无歌词`（带柔和文字投影，不遮挡壁纸）；当在「歌词」Tab 传入非空回调时，保留完整的导入与文件夹管理按钮。

### 2.3 纯本地曲库实时搜索、多维排序与批量管理（对齐酷狗/网易云，零联网）
1. **Domain 层（纯 Dart）**：
   - 新增 `lib/domain/models/library_sort.dart`：
     - `enum LibrarySortField { folderAndTitle, title, artist, album, duration, lastModified }`（中文展示名：`默认排序`、`按歌名`、`按歌手`、`按专辑`、`按时长`、`按时间`），提供 `storageKey` / `fromStorageKey` / `displayName`。
     - 不可变 `LibrarySortConfig`：`field: LibrarySortField`、`ascending: bool`（默认 `folderAndTitle` + `ascending: true`），提供 `toJson` / `fromJson` / `copyWith` / `==` / `hashCode`。
   - 扩展 `lib/domain/models/library_index.dart`：
     - 新增 `excludedFilePaths: List<String>`（默认 `const []`，向后兼容旧 JSON！），用于记录用户「仅从曲库移除（不删磁盘文件）」的规范化路径，避免下次重新扫描时被用户手动移除的曲目又自动复活（同时提供恢复/清空排除列表能力或在 `MusicLibraryScanner` 中过滤这些路径！）。
   - 扩展 `lib/domain/repositories/library_repository.dart`（同步更新 `LibraryRepositoryImpl` 与测试 Fake）：
     - 新增 `Future<LibraryIndex> removeTracks(Set<String> trackIds, {bool deleteFiles = false})`：
       - `deleteFiles == false`：从 `tracks` 移除并将规范化路径加入 `excludedFilePaths` 后原子保存；
       - `deleteFiles == true`：逐个删除磁盘上对应音频文件（若某个文件已不存在则忽略，若删除失败记录错误但不中断其余曲目），并从 `tracks` 移除后原子保存。
     - 可选新增 `Future<LibraryIndex> clearExcludedPaths()` 便于用户需要时恢复隐藏曲目。
   - 扩展 `lib/domain/repositories/settings_repository.dart`（同步更新 `SettingsRepositoryImpl` 与测试 Fake）：
     - 新增 `Future<LibrarySortConfig> loadLibrarySortConfig()` 与 `Future<void> saveLibrarySortConfig(LibrarySortConfig config)`。
2. **Core Utils 层（纯 Dart 算法）**：
   - 新增 `lib/core/utils/library_query.dart`：
     - `List<Track> filterAndSortTracks(List<Track> tracks, {String query = '', String? folderName, required LibrarySortConfig sort})`：
       - **100% 本地内存过滤**：按 `query.trim().toLowerCase()` 支持多关键字空格分词（如 `周杰伦 flac` 或 `daylight maroon`），同时匹配 `title`、`artist`、`album`、`folderName`、`fileName`、`format`；
       - 稳定排序支持 6 种 `LibrarySortField` 与 `ascending` / 降序切换（中文/英文忽略大小写比较，并列时按路径稳定兜底）。
3. **Scanner 适配**：
   - 更新 `lib/data/scanner/music_library_scanner.dart`：扫描时自动跳过 `previousIndex.excludedFilePaths` 中的规范化路径（并保留该列表）。
4. **Presentation Provider 适配**：
   - 更新 `lib/presentation/providers/library_provider.dart`：
     - `LibraryState` 新增：`searchQuery: String`、`sortConfig: LibrarySortConfig`、`selectionMode: bool`、`selectedTrackIds: Set<String>`。
     - 启动时加载持久化的 `LibrarySortConfig`。
     - 提供动作：`setSearchQuery(String)`、`setSortField(LibrarySortField)`、`toggleSortDirection()`、`toggleSelectionMode([bool?])`、`toggleTrackSelection(String trackId)`、`selectAllTracks(Iterable<String> trackIds)`、`clearSelection()`、`removeSelectedTracks({bool deleteFiles = false})`。
     - **Windows 文件占用防护**：批量删除本地文件前，若选中集合包含 `playbackProvider` 当前正在播放的曲目，先调用 `playbackProvider.notifier.stopForFileDeletion()`（或 `stop()`）释放 `libmpv` 文件句柄，再安全删除磁盘文件！
5. **Presentation UI（`lib/presentation/pages/library_page.dart`）**：
   - 保持当前精致的 **Rhine-Lab 建筑细线风格**（`AceIcon` / `AceIconButton` / 1px 细描边，不要改回笨重圆角气泡！）：
   - **曲库工具栏**（曲库非空时显示，三尺寸 `1180x740` / `920x620` / `390x844` 零溢出）：
     - **本地搜索框**（`key: ValueKey('library-search-input')`，简洁细边透明底，带清除按钮，提示 `搜索歌名 / 歌手 / 专辑`）；
     - **排序菜单 / 胶囊**（切换排序字段 + 升/降序切换按钮 `key: ValueKey('library-sort-direction')`）；
     - **「批量管理」按钮**（`key: ValueKey('library-batch-toggle')`）；
     - 原有「添加文件夹」「重新扫描」与已添加目录标签保持清晰整齐。
   - **批量选择工具栏**（`selectionMode == true` 时平滑浮现）：
     - 展示 `已选 N 首`、`全选`、`取消全选`、`从曲库移除`、`删除本地文件`（点击弹出二次确认弹窗，明确列出将永久删除 N 个本地文件，确认后才执行删除！）、`完成`。
     - 多选模式下每行曲目左侧显示勾选框（点击整行即可切换勾选，不再误触发播放！）。

### 2.4 测试与静态检查
1. 单元测试（`test/unit/`）：
   - 更新 `test/unit/audio_effect_test.dart` 与 `test/unit/audio_effect_notifier_test.dart`：验证新滤镜链**绝不包含** `extrastereo` / `aecho` / `dynaudnorm`，均使用 `format=format=floatp` + `lavfi=[equalizer=...]`，且验证 `loudnessNormalization` 正确驱动 `setReplayGain(true/false)`！
   - 新增 `test/unit/library_query_test.dart`：覆盖多关键词本地搜索、大小写与中文匹配、6 种排序字段的升/降序稳定性、以及 `LibraryRepositoryImpl.removeTracks`（仅从曲库移除写入 `excludedFilePaths` 重扫不复活 vs `deleteFiles: true` 真实删除临时文件）。
2. Widget 测试（更新 `test/widget/settings_page_test.dart`、`test/widget/pure_listening_page_test.dart`、`test/widget/app_smoke_test.dart` 并新增 `test/widget/library_management_test.dart`）：
   - 验证纯净舞台中**不存在**「导入 `.lrc`」按钮，且风格切换依然丝滑可用（含 1/2/3 快捷键）；
   - 验证在「全部音乐」中输入搜索词实时过滤列表、切换排序顺序、进入批量管理全选/取消全选/从曲库移除、以及点击「删除本地文件」弹出二次确认并执行删除（覆盖三尺寸无溢出！）；
   - 验证搜索框输入 `Space` / `M` / `←` / `→` 时**不会误触发**全局播放快捷键！
3. 命令验证：
   - `flutter analyze`：0 issues。
   - `flutter test`：全部通过。
   - `flutter build windows --debug`：成功编译。

## 3. 范围限制
- 本任务**不要提前实现退出时的桌面底层悬浮窗**（留待 `T011` 专注实现）。
- **严禁加入任何登录、联网请求、在线曲库搜索或推荐功能**，搜索 100% 限于本地已扫描曲库！
- 严格遵守 `AGENTS.md` 硬性约束：`lib/domain/` 零 Flutter UI / `media_kit` / `window_manager` 导入；禁止硬编码本机绝对路径；禁止修改 `AGENTS.md`、`docs/`、`scripts/`。

## 4. 验收标准
- `lib/domain/` 无任何 Flutter UI / `media_kit` / `window_manager` 导入。
- `buildMpvAudioFilterGraph` 生成的任意非空滤镜字符串均为 `libmpv-2.dll` 实机支持的 `format=format=floatp...` + `lavfi=[equalizer=...]` 语法。
- `flutter analyze` 0 issues。
- `flutter test` 全部通过。
- `flutter build windows --debug` 成功生成 Windows 可执行文件。
