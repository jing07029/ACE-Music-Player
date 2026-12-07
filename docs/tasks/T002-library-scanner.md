# T002 — 核心数据模型、本地存储与增量曲库扫描器

- **阶段**：阶段 1（核心数据与曲库引擎）
- **前置条件**：`T001` 已验收完成
- **执行方**：Codex
- **验收方**：架构师（Antigravity）

## 1. 任务目标
实现 `Track` 核心领域模型、本地原子 JSON 索引持久化、后台 `Isolate` 增量音频扫描与封面去重缓存，并打通主界面「选择音乐文件夹 → 增量扫描 → 曲目与文件夹列表展示」闭环，配套完整单元测试与 Widget 测试。

## 2. 具体要求

### 2.1 Domain 层（纯 Dart，严禁依赖 Flutter UI 或平台窗口库）
1. `lib/domain/models/track.dart`：实现不可变 `Track` 模型，字段严格对齐 `docs/ARCHITECTURE.md` 第 3.1 节：
   - `id: String`
   - `filePath: String`
   - `fileName: String`
   - `folderName: String`（位于扫描根目录直接下层时使用根目录名，位于子目录时使用所属直接父文件夹名）
   - `title: String`
   - `artist: String`
   - `album: String`（缺失时默认 `'未知专辑'`）
   - `durationMs: int`
   - `format: String`（小写无点扩展名，例如 `'flac'`、`'mp3'`）
   - `bitrate: int?`
   - `coverCachePath: String?`
   - `customLyricPath: String?`
   - `lastModifiedMs: int`
   - 提供 `copyWith`、`toJson`、`fromJson`、`==`、`hashCode`。
2. `lib/domain/models/library_index.dart`：不可变索引模型，包含 `rootDirectories: List<String>`、`autoDetectedLyricDirs: List<String>`、`tracks: List<Track>`、`updatedAtMs: int`，提供 `toJson` / `fromJson` / `copyWith`。
3. `lib/domain/models/library_scan_progress.dart`：不可变扫描进度模型，包含 `totalFiles: int`、`processedFiles: int`、`currentFileName: String`、`addedCount: int`、`reusedCount: int`、`removedCount: int`。
4. `lib/domain/repositories/library_repository.dart`：抽象接口 `LibraryRepository`，至少定义：
   - `Future<LibraryIndex> loadIndex()`
   - `Future<LibraryIndex> scanDirectories(List<String> rootDirectories, {void Function(LibraryScanProgress progress)? onProgress})`
   - `Future<LibraryIndex> addDirectory(String directoryPath, {void Function(LibraryScanProgress progress)? onProgress})`
   - `Future<LibraryIndex> removeDirectory(String directoryPath)`
   - `Future<LibraryIndex> updateTrackCustomLyric(String trackId, String? lyricPath)`

### 2.2 Core Utils 层（纯 Dart）
1. `lib/core/utils/track_id.dart`：
   - 根据规范化文件路径生成稳定跨平台哈希 ID（统一分隔符为 `/`；Windows 路径归一化小写处理；使用纯 Dart 确定性哈希算法或 `crypto` SHA-256；若引入 `crypto` 需显式添加到 `pubspec.yaml`）。
2. `lib/core/utils/filename_parser.dart`：
   - 当音频内嵌 Tag 缺失 `title` 或 `artist` 时，从文件名提取 `artist` 与 `title`：
     - 去除扩展名与首尾空白。
     - 优先按 `' - '` 分割（兼容 `' – '`、`' — '`），左侧为 `artist`，右侧为 `title`（若歌名中还含 `' - '` 保留在 `title` 中）。
     - 保留中文、全角顿号 `、`（多歌手）及括号说明信息。
     - 若无分隔符，则 `artist = '未知歌手'`，`title = 去扩展名文件名`。
3. `lib/core/utils/duration_formatter.dart`：
   - 将毫秒格式化为 `mm:ss` 或 `h:mm:ss`（负数/0 输出 `00:00`）。

### 2.3 Data 层（存储与增量扫描）
1. `lib/data/storage/local_json_store.dart`：
   - 提供 JSON Map 的原子读写（先写入同目录 `.tmp` 临时文件再替换目标文件），若目标文件不存在或 JSON 损坏，优雅降级返回 `null` 而非抛出未捕获异常。
2. `lib/data/scanner/cover_cache_manager.dart`：
   - 对提取到的内嵌封面字节计算确定性内容哈希，写入 `<cacheDir>/covers/<hash>.<ext>`（按 MIME 类型或魔数识别 `.jpg`/`.png`/`.webp`，默认 `.jpg`）；若目标文件已存在则直接复用路径，实现封面去重缓存。
3. `lib/data/scanner/metadata_extractor.dart`：
   - 使用 `audio_metadata_reader` 读取单文件元数据（`title`、`artist`、`album`、`duration`、`bitrate` 及第一张内嵌图片字节）。
   - 单文件损坏或不支持时不得中断整个扫描：捕获异常后自动回退到 `filename_parser` 并保留 `durationMs = 0`。
   - 元数据解析必须支持通过 `Isolate.run` 分批在后台执行，避免数百首无损 FLAC 阻塞 UI 帧。
4. `lib/data/scanner/music_library_scanner.dart`：
   - 递归遍历所有 `rootDirectories`，仅收集扩展名在 `supportedAudioExtensions` 中的文件（大小写不敏感），路径一律使用 `package:path`。
   - 同步自动识别扫描过程中发现的名为 `Lyric` / `Lyrics`（大小写不敏感）的子目录，记录到 `autoDetectedLyricDirs` 供 `T005` 使用。
   - **增量复用**：对比旧索引中同规范化路径曲目的 `lastModifiedMs`；若未变化（且若存在 `coverCachePath` 时确认缓存文件仍在磁盘上），直接复用旧 `Track` 并**保留 `customLyricPath`**；若磁盘上文件已被删除则从结果中移除。
   - 扫描期间按批汇报 `LibraryScanProgress`。
   - 输出曲目按 `folderName`（升序）→ `title`（升序）稳定排序。
5. `lib/data/storage/library_repository_impl.dart`：
   - 实现 `LibraryRepository`，默认基于 `path_provider` 的应用支持目录存储 `library_index.json` 与 `covers/` 缓存，并支持通过构造函数注入自定义目录与 scanner 以便纯 Dart 单元测试。

### 2.4 Presentation 层最小闭环接线
1. `lib/presentation/providers/library_provider.dart`：
   - 使用 `flutter_riverpod`（适配当前 `^3.5.0` 的 `Notifier` / `NotifierProvider` API）管理曲库状态：
     - `index: LibraryIndex`
     - `isLoading: bool`
     - `isScanning: bool`
     - `scanProgress: LibraryScanProgress?`
     - `selectedFolder: String?`（用于文件夹 Tab 筛选）
     - `selectedTrackId: String?`（点击曲目时记录预选曲目）
     - `errorMessage: String?`
   - 启动时自动加载本地已有缓存索引；提供 `addDirectory(String path)`、`rescanAll()`、`removeDirectory(String path)`、`selectFolder(String? folder)`、`selectTrack(String trackId)`。
2. 更新 `lib/presentation/shell/app_shell.dart`（可按需拆分子组件至 `lib/presentation/pages/` 或 `lib/presentation/widgets/`）：
   - 空态下的「选择音乐文件夹」按钮接入 `file_selector` 的 `getDirectoryPath()`，选中目录后触发扫描并展示扫描进度（如 `正在扫描 42 / 378`）。
   - 「全部音乐」页：
     - 有曲目时在顶部显示曲目统计、`添加文件夹`、`重新扫描`按钮与已添加根目录标签（支持移除）。
     - 展示毛玻璃风格曲目列表（封面缩略图/默认图标、歌名、歌手、专辑、格式标签如 `FLAC`/`MP3`、格式化时长）；点击条目高亮选中并在底部播放条占位区显示选中曲目标题与歌手。
   - 「文件夹」页：
     - 按 `folderName` 分组展示子文件夹卡片/列表与曲目数量，点击某个文件夹可查看该文件夹下的曲目列表，并支持返回全部文件夹。
   - 保持响应式布局（`>= 900` 侧边栏，`< 900` 底部导航栏），禁止在任意测试尺寸下出现 RenderFlex 溢出。

### 2.5 测试与静态检查
1. 单元测试（`test/unit/`）：
   - `test/unit/filename_parser_test.dart`：覆盖中英文、`Artist - Title`、全角顿号 `、`、含括号、含多连字符、无分隔符等场景。
   - `test/unit/track_model_test.dart`：覆盖 `Track` / `LibraryIndex` JSON 往返序列化、稳定 ID 与路径大小写/分隔符归一化、时长格式化。
   - `test/unit/library_scanner_test.dart`：基于 `Directory.systemTemp.createTemp` 构建临时曲库目录（含中文子目录、多格式音频假文件、非音频文件、独立 `Lyric/` 目录），验证：
     - 递归扫描与格式过滤；
     - 自动识别 `Lyric/` 目录；
     - 增量复用（`lastModifiedMs` 未变时不重扫，且保留 `customLyricPath`）；
     - 文件修改后触发更新、文件删除后自动清理；
     - `LocalJsonStore` 原子写入与损坏 JSON 恢复；
     - `CoverCacheManager` 按内容哈希去重写入。
2. Widget 测试（`test/widget/app_smoke_test.dart`）：
   - 使用内存假 `LibraryRepository` 注入 `ProviderScope(overrides: [...])`，避免 Widget 测试触碰真实磁盘。
   - 保留三尺寸空态渲染与切页冒烟测试，并新增“有曲库数据时的全部音乐列表与文件夹分组浏览”测试。
3. 命令验证：
   - `flutter analyze`：0 issues。
   - `flutter test`：全部通过。
   - `flutter build windows --debug`：成功编译。

## 3. 范围限制
- 本任务**不要接入 `media_kit` 播放逻辑**（留待 `T003`）；点击曲目仅选中并在底栏预览曲目信息即可。
- **不要提前实现 LRC 歌词解析与壁纸导入**（留待 `T004 ~ T005`）。
- 严格遵守 `AGENTS.md` 硬性约束：禁止硬编码任何本机绝对路径（如 `D:\KuGou\Processed`）；禁止修改 `AGENTS.md`、`docs/`、`scripts/`。

## 4. 验收标准
- `lib/domain/` 无任何 Flutter UI 导入。
- `flutter analyze` 0 issues。
- `flutter test` 全部通过（含新增的全部单测与 Widget 测试）。
- `flutter build windows --debug` 成功生成 Windows 可执行文件。
