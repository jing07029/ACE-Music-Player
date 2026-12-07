# T006 — 沉浸式播放页与同步滚动歌词 UI

- **阶段**：阶段 3（歌词交互与沉浸式体验 · 里程碑 M3 闭环）
- **前置条件**：`T005` 已验收完成
- **执行方**：Codex
- **验收方**：架构师（Antigravity）

## 1. 任务目标
将 `T005` 的歌词解码/解析/智能匹配引擎接入主应用，构建高颜值沉浸式播放与歌词页面（封面呼吸动效、双语同步高亮滚动、手动滚动临时暂停自动跟随、点击歌词精确 Seek、快捷手动导入/解绑 `.lrc` 及歌词文件夹管理），达成 **里程碑 M3（完整歌词体验）**。

## 2. 具体要求

### 2.1 局部底层衔接（小范围增强）
1. `lib/data/lyrics/lyric_repository_impl.dart`：
   - 将默认内嵌歌词读取（`readMetadata(File(path)).lyrics`）放入 `Isolate.run` 执行，避免切歌读取大体积无损 FLAC 时阻塞主线程动画帧。
2. `lib/presentation/providers/library_provider.dart`：
   - 在 `LibraryNotifier` 中新增 `Future<void> updateTrackCustomLyric(String trackId, String? lyricPath)`，通过 `LibraryRepository.updateTrackCustomLyric` 原子持久化并同步更新 `LibraryState.index`（切歌或重载后绑定关系不丢失）。

### 2.2 Presentation Provider 层（歌词状态管理）
1. `lib/presentation/providers/lyric_provider.dart`：
   - `lyricRepositoryProvider`：`Provider<LyricRepository>`（默认创建 `LyricRepositoryImpl(settingsRepository: ref.watch(settingsRepositoryProvider))`）。
   - `lyricProvider`：`NotifierProvider<LyricNotifier, LyricState>`：
     - `LyricState` 包含：`trackId: String?`、`document: LyricDocument?`、`lyricDirectories: List<String>`、`isLoading: bool`、`noticeMessage: String?`、`errorMessage: String?`。
     - 启动时加载持久化的用户自定义 `lyricDirectories`。
     - 自动监听：
       - `playbackProvider.select((s) => s.currentTrack)`：当前曲目变化或其 `customLyricPath` 变化时，自动调用 `lyricRepository.resolveForTrack(track, additionalSearchDirectories: library.index.autoDetectedLyricDirs)` 解析歌词；必须使用递增 `revision` 票据防止快速切歌时旧异步结果覆盖最新曲目歌词！
       - `libraryProvider.select((s) => s.index.autoDetectedLyricDirs)`：自动发现的 `Lyric/` 目录变化时重新解析当前曲目歌词。
     - 提供方法：
       - `Future<void> importAndBindLyric(String filePath)`：校验存在且可读并加载 `.lrc`（失败时上报友好错误不崩溃），调用 `libraryProvider.notifier.updateTrackCustomLyric(currentTrack.id, filePath)` 持久化绑定，立即刷新 `document`（`sourceType: LyricSourceType.customBound`）并给出提示 `'已绑定歌词文件'`。
       - `Future<void> clearCustomLyric()`：解除当前曲目的手动绑定（置为 `null`）并自动重新执行智能匹配。
       - `Future<void> addLyricDirectory(String directoryPath)` / `Future<void> removeLyricDirectory(String directoryPath)`：持久化歌词搜索文件夹并立即重新解析当前曲目歌词。
       - `Future<void> reloadCurrent()` / `void reportError(Object error)`。

### 2.3 同步滚动歌词组件（`lib/presentation/widgets/synced_lyrics_view.dart`）
1. 接收参数：`document: LyricDocument?`、`activeIndex: int`、`isLoading: bool`、`onSeekLine: ValueChanged<Duration>`、`onImportLyric: VoidCallback`、`onManageDirectories: VoidCallback`。
2. **丝滑自动滚动与手动浏览共存**：
   - 当 `activeIndex` 变化且处于自动跟随模式时，平滑滚动使高亮行定位在视口中上部舒适阅读区（约 `alignment: 0.4`），动画 `320~380ms` + `Curves.easeOutCubic`。
   - 监听用户主动滚动（如 `NotificationListener<UserScrollNotification>` / 拖拽手势）：用户手动滚屏浏览歌词时暂时挂起自动跟随（约 3.5 秒无滚动后自动恢复；组件 `dispose` 时必须正确释放 `Timer` 与 `ScrollController`，绝不残留挂起定时器导致测试报 pending timer！）。
   - 用户点击某行歌词跳转后立即恢复自动跟随。
3. **视觉层次与双语排版**：
   - 使用顶部/底部柔和淡出渐变遮罩（`ShaderMask`），让滚动歌词自然融入毛玻璃背景。
   - 高亮行：醒目大号粗体纯白（`21~23px`）+ 主题强调色微光/左侧强调条；若有双语翻译 `line.translation`，在下方柔和展示（`14~15px`，较高可读性浅白）。
   - 非高亮行：适度透明（`15~16px`），平滑过渡字号/透明度，确保在任意壁纸 + 遮罩下依然清晰。
4. **点击歌词精确 Seek**：
   - `document.isSynced == true` 时，每行支持点击（桌面端鼠标悬停显示手型与微弱圆角背景），回调 `onSeekLine(Duration(milliseconds: max(0, line.timestampMs - document.offsetMs)))`（自动抵消 LRC `offsetMs`，点击哪句就精准跳到哪句发声时刻！）。
5. **非同步歌词与空态**：
   - `isSynced == false`：顶部提示「纯文本歌词（无时间轴）」，居中可滚动展示全部歌词行（不可点击 Seek）。
   - 未匹配到歌词：展示精致毛玻璃空态卡片，提供直达的「导入 .lrc 歌词」与「管理歌词文件夹」按钮。

### 2.4 沉浸式播放与歌词页（`lib/presentation/pages/lyrics_page.dart`）
1. 接收可选测试注入回调：`pickLyricFile: Future<String?> Function()?`、`pickLyricDirectory: Future<String?> Function()?`（默认分别使用 `file_selector` 的 `openFile` 过滤 `.lrc` 和 `getDirectoryPath()`）。
2. **无曲目空态**：当 `playbackProvider.currentTrack == null` 时展示引导卡片（提示前往「全部音乐」选择曲目播放，并可提供「前往曲库」回调按钮）。
3. **有曲目时的响应式沉浸式布局**：
   - **宽屏（`>= 860px`）双栏布局**：
     - 左侧（约 36~38% 宽度，上限 360px）：
       - 专辑封面大卡片（圆角 + 强调色柔和投影 + 播放中/暂停状态平滑呼吸缩放 `AnimatedScale` 动效，无无限循环动画泄漏）；
       - 歌名、歌手、专辑、音频格式徽章与歌词来源徽章（`手动绑定` / `内嵌歌词` / `同目录匹配` / `精准匹配` / `智能匹配` / `未匹配`）；
       - 快捷操作区：「导入 .lrc」按钮、当已绑定时显示「解绑歌词」按钮、「歌词文件夹」管理按钮（点击弹出毛玻璃弹窗展示自动识别的 `Lyric/` 目录与用户手动添加的歌词目录，支持添加与移除）。
     - 右侧（剩余宽度）：全高度 `SyncedLyricsView`。
   - **窄屏（`< 860px`）紧凑纵排布局**：
     - 顶部紧凑曲目信息与快捷操作行（小封面 + 歌名/歌手 + 快捷导入 `.lrc` / 歌词文件夹图标按钮）；
     - 下方 `Expanded` 承载 `SyncedLyricsView`。
   - 所有尺寸（`1180x740`、`920x620`、`390x844`）严格零溢出！

### 2.5 主壳与底部播放条联动
1. 更新 `lib/presentation/shell/app_shell.dart`：
   - 将「歌词」Tab（`_selectedIndex == 2`）正式替换为 `LyricsPage(onGoToLibrary: () => _select(0))`。
   - 为 `PlaybackBar` 传入 `onOpenLyrics: () => _select(2)`。
2. 更新 `lib/presentation/widgets/playback_bar.dart`：
   - 点击底部播放栏左侧的封面/歌曲信息区可一键直达「歌词」沉浸页（悬停显示手型与 tooltip `'查看沉浸歌词'`）。

### 2.6 测试与静态检查
1. 单元测试（`test/unit/lyric_notifier_test.dart`）：
   - 在 `test/support/playback_fakes.dart` 中补充 `FakeLyricRepository`。
   - 验证：切歌自动解析并传入 `autoDetectedLyricDirs`、快速切歌丢弃过期异步结果、`importAndBindLyric` 持久化绑定并立即生效、`clearCustomLyric` 解除绑定并回退自动匹配、`addLyricDirectory` / `removeLyricDirectory` 持久化并触发重解析。
2. Widget 测试（`test/widget/lyrics_page_test.dart` 并同步维护 `test/widget/app_smoke_test.dart`）：
   - 覆盖 `1180x740`、`920x620`、`390x844` 三种尺寸无溢出渲染（无曲目空态、无歌词空态、双语同步歌词播放态）。
   - 验证播放进度推进时高亮行随 `activeLineIndexAt` 同步变化，且**点击某行歌词触发 `seek` 到对应的偏移校正时间**。
   - 验证通过注入 `pickLyricFile` 点击「导入 .lrc」完成手动绑定并立即渲染新歌词。
   - 验证在主壳点击底部播放条曲目信息区可跳转到沉浸歌词页。
3. 命令验证：
   - `flutter analyze`：0 issues。
   - `flutter test`：全部通过（零 pending timer / 零溢出）。
   - `flutter build windows --debug`：成功编译。

## 3. 范围限制
- 本任务聚焦沉浸式播放/歌词 UI 与歌词绑定交互，**不要提前实现全局搜索框、快捷键或 Release 打包**（留待 `T007 ~ T008`）。
- 严格遵守 `AGENTS.md` 硬性约束：`lib/domain/` 禁止依赖 Flutter UI / `media_kit`；禁止硬编码任何本机绝对路径；禁止修改 `AGENTS.md`、`docs/`、`scripts/`。

## 4. 验收标准
- `lib/domain/` 无任何 Flutter UI / `media_kit` 导入。
- `flutter analyze` 0 issues。
- `flutter test` 全部通过。
- `flutter build windows --debug` 成功生成 Windows 可执行文件。
