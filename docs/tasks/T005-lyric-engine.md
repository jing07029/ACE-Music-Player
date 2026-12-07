# T005 — LRC 歌词解析器与酷狗智能匹配引擎

- **阶段**：阶段 3（歌词系统底层引擎）
- **前置条件**：`T004` 已验收完成
- **执行方**：Codex
- **验收方**：架构师（Antigravity）

## 1. 任务目标
构建纯 Dart / Data 层的完整歌词引擎：支持 UTF-8 / BOM / UTF-16 / GBK 容错解码、标准与增强 LRC 解析（多时间戳、偏移量、双语合并、非同步回退）、以及覆盖真实曲库痛点（同歌名不同歌手区分、酷狗哈希后缀 `Artist - Title-<hash>-<id>-00000000.lrc`、用户手动绑定与独立 `Lyric/` 文件夹）的多级智能匹配引擎与全面单元测试。

## 2. 具体要求

### 2.1 依赖声明
- 在 `pubspec.yaml` 的 `dependencies` 中显式声明 `charset: ^2.0.1`（当前已在 `pubspec.lock` 中作为间接依赖存在），用于纯 Dart 跨平台 GBK 歌词容错解码。

### 2.2 Domain 层（纯 Dart，严禁依赖 Flutter UI / `media_kit`）
1. `lib/domain/models/lyric_line.dart`：
   - 不可变 `LyricLine`：`timestampMs: int`、`text: String`、`translation: String?`，提供 `copyWith`、`==`、`hashCode`。
2. `lib/domain/models/lyric_document.dart`：
   - 定义 `enum LyricSourceType { customBound, embedded, sameDirectory, lyricFolderExact, lyricFolderFuzzy, none }`。
   - 不可变 `LyricDocument`：
     - `lines: List<LyricLine>`（不可变且按 `timestampMs` 升序）
     - `offsetMs: int`（默认 `0`）
     - `sourcePath: String?`
     - `isSynced: bool`
     - `sourceType: LyricSourceType`
     - 提供 `int activeLineIndexAt(int positionMs)`：
       - 若 `!isSynced` 或 `lines.isEmpty`，返回 `-1`。
       - 应用标准 LRC 偏移约定：`effectiveMs = positionMs + offsetMs`（正偏移让歌词提前显示，负偏移让歌词延后显示）。
       - 使用二分查找返回最后一个满足 `line.timestampMs <= effectiveMs` 的索引；若 `effectiveMs < lines.first.timestampMs` 返回 `-1`。
3. `lib/domain/repositories/lyric_repository.dart`：
   - 抽象接口 `LyricRepository`：
     - `Future<LyricDocument?> resolveForTrack(Track track, {List<String> additionalSearchDirectories = const []})`
     - `Future<LyricDocument> loadFromFile(String filePath, {LyricSourceType sourceType = LyricSourceType.customBound})`
     - `Future<List<String>> loadLyricDirectories()`
     - `Future<void> saveLyricDirectories(List<String> directories)`
4. 扩展 `lib/domain/repositories/settings_repository.dart`（并同步更新 `lib/data/storage/settings_repository_impl.dart` 及 `test/support/playback_fakes.dart`）：
   - 新增：
     - `Future<List<String>> loadLyricDirectories()`
     - `Future<void> saveLyricDirectories(List<String> directories)`

### 2.3 Core Utils 层（纯 Dart 归一化算法）
1. `lib/core/utils/lyric_normalizer.dart`：
   - `String stripKugouSuffix(String baseName)`：
     - 剥离酷狗尾部哈希与 ID 特征（例如 `-<16~64位hex>-<数字>-<数字>` 或 `-<32位hex>-<数字>` 等常见变体），同时**保留正常歌名/歌手中的连字符**（如 `Spider-Man`、`A-Lin`、`Part - 2`）。
   - `String normalizeLyricText(String input, {bool stripParentheticals = false})`：
     - 统一小写、全角字符转半角（空格、括号、标点与英数字）、去除常见标点与多余空白；当 `stripParentheticals == true` 时额外剔除括号内版本后缀（如 `(Live)`、`(feat. ...)`、`（伴奏）`、`[Explicit]`）以辅助宽松匹配。
   - `Set<String> extractArtistTokens(String artist)`：
     - 按常见多歌手分隔符（`、`、`,`、`&`、`/`、`×`、`feat.`、`ft.`、`featuring`）拆分为归一化歌手词元集合，过滤空词与 `'未知歌手'` / `'unknown artist'`。

### 2.4 Data 层（解码、解析、匹配与仓库实现）
1. `lib/data/lyrics/lrc_decoder.dart`：
   - `String decodeLyricBytes(List<int> bytes)`：
     1. 识别 UTF-8 BOM（`EF BB BF`）去 BOM 后按 UTF-8 解码；
     2. 识别 UTF-16 LE BOM（`FF FE`）与 UTF-16 BE BOM（`FE FF`）正确解码；
     3. 尝试严格 UTF-8 解码（`utf8.decode(bytes, allowMalformed: false)`）；
     4. 若触发 `FormatException`，回退至 `gbk.decode(bytes, allowMalformed: true)`（兼容中文 GBK 编码 `.lrc`）；
     5. 若仍异常，最终回退至 `utf8.decode(bytes, allowMalformed: true)`，确保永不崩溃。
2. `lib/data/lyrics/lrc_parser.dart`：
   - `LyricDocument parseLrc(String content, {String? sourcePath, LyricSourceType sourceType = LyricSourceType.none})`：
     - 支持时间戳格式：`[mm:ss.xxx]`、`[mm:ss.xx]`（百分秒 × 10）、`[mm:ss.x]`（十分秒 × 100）、`[mm:ss]`、`[mm:ss:xx]`（冒号百分秒变体）以及超过 60 分钟的 `[mmm:ss.xx]`。
     - 支持单行多时间戳展开：`[00:12.34][01:23.45]副歌`。
     - 支持 `[offset:±ms]` 偏移标签（允许标签内空格，多个 offset 取最后一个有效值）。
     - 过滤常见元标签行（`[ti:]`、`[ar:]`、`[al:]`、`[by:]`、`[id:]`、`[hash:]`、`[total:]`、`[sign:]`、`[qq:]`、`[length:]` 等）。
     - 剥离行内增强 LRC 逐字时间戳（如 `<00:12.34>`），保持整行可读。
     - **双语歌词自动合并**：按时间升序排序后，将相同 `timestampMs` 的连续非空行合并为同一条 `LyricLine`（首行为 `text`，次行为 `translation`；若超过两行则将后续行以换行追加到 `translation`）；纯空白占位时间戳行合理忽略或避免覆盖已有歌词。
     - **非同步纯文本降级**：若文件不含任何有效时间戳但存在非空文本行，返回 `isSynced: false` 的 `LyricDocument`（保留逐行文本供静态展示）。
3. `lib/data/lyrics/lyric_matcher.dart`：
   - 按 `docs/ARCHITECTURE.md` 第 4.2 节严格实现优先级与评分匹配：
     1. **用户手动绑定**：`track.customLyricPath` 存在且文件可读 → `LyricSourceType.customBound`；
     2. **音频内嵌歌词**：通过可注入的回调（默认用 `audio_metadata_reader` 读取 `metadata.lyrics`，捕获异常防止坏文件中断）读取非空内嵌歌词 → `LyricSourceType.embedded`；
     3. **同目录同名精确匹配**：与音频文件同目录、同主文件名（忽略扩展名大小写）的 `.lrc` → `LyricSourceType.sameDirectory`；
     4. **目录智能匹配**（搜索范围：同目录其他 `.lrc` + `additionalSearchDirectories`（如自动识别的 `Lyric/` 目录）+ 用户配置的歌词文件夹，递归收集 `.lrc` 文件并去重）：
        - 对每个候选 `.lrc` 去扩展名并执行 `stripKugouSuffix`，解析 `(candidateArtist, candidateTitle)`；
        - 与曲目的 `(track.artist, track.title)` 以及由 `track.fileName` 解析出的备用 `(fileArtist, fileTitle)` 进行比对打分：
          - 归一化主干精确一致（`exact`）：最高优先级（`LyricSourceType.lyricFolderExact`）；
          - 歌名精确匹配 + 歌手词元匹配（含多歌手交集或一方包含另一方）：高分（`LyricSourceType.lyricFolderFuzzy`）；
          - 去括号后歌名匹配 + 歌手匹配：中高分；
          - 仅当曲目或候选其中一方**缺失有效歌手信息**（如为空或 `未知歌手`）时，才允许仅凭歌名精确匹配命中（中等分）；
          - **硬性防误匹配红线（同名歌曲区分）**：当曲目与候选**均具有有效歌手名**，但双方歌手词元**完全无交集**时，**必须拒绝匹配**（不得把 `David Kushner - Daylight-...lrc` 误配给 `Maroon 5 - Daylight.flac`！）。
          - 低于安全阈值一律返回 `null`，宁缺毋滥。
4. `lib/data/lyrics/lyric_repository_impl.dart`：
   - 实现 `LyricRepository`，组合 `LrcDecoder`、`LrcParser`、`LyricMatcher`、默认内嵌歌词读取器与 `SettingsRepository`（支持依赖注入便于纯 Dart 单元测试）。

### 2.5 测试与静态检查
1. 单元测试（`test/unit/`）：
   - `test/unit/lrc_parser_test.dart`：
     - 覆盖多时间戳、`[mm:ss.x/.xx/.xxx/:xx]`、`[offset:+/-]`、元标签过滤、增强 `<00:12.34>` 剥离、同时间戳双语合并、纯文本非同步降级、`activeLineIndexAt` 二分查找边界（首句前、精确命中、中间区间、末句后、正负偏移）。
     - 覆盖 `decodeLyricBytes`：UTF-8、UTF-8 BOM、UTF-16 LE/BE BOM、真实 GBK 中文字节无乱码解码。
   - `test/unit/lyric_matcher_test.dart`：
     - 覆盖 `stripKugouSuffix`（剥离酷狗哈希后缀且保留 `Spider-Man` 等合法连字符）与 `extractArtistTokens`（全角顿号、逗号、`feat.` 等）。
     - 覆盖完整优先级顺序：`customBound` > `embedded` > `sameDirectory` > `lyricFolderExact` > `lyricFolderFuzzy`。
     - **重点验证同名不同歌手隔离**：临时 `Lyric/` 目录下放置 `Maroon 5 - Daylight-<32hex>-111-00000000.lrc` 与 `David Kushner - Daylight-<32hex>-222-00000000.lrc`，验证两首 `Daylight` 各自精准匹配；并验证当只存在 David Kushner 的 `.lrc` 时，`Maroon 5 - Daylight.flac` 返回 `null` 绝不误配！
     - 覆盖中文多歌手（如 `周杰伦、费玉清 - 千里之外`）与 `LyricRepositoryImpl` 端到端临时目录加载与目录偏好持久化。
2. 命令验证：
   - `flutter analyze`：0 issues。
   - `flutter test`：全部通过（既有 48 项 + 新增全部歌词单测）。
   - `flutter build windows --debug`：成功编译。

## 3. 范围限制
- 本任务聚焦歌词底层模型、解码、解析、匹配与仓库层，**不要在本任务实现沉浸式播放/歌词 UI 页面**（留待 `T006`）。
- 严格遵守 `AGENTS.md` 硬性约束：`lib/domain/` 禁止依赖 Flutter UI / `media_kit`；禁止硬编码任何本机绝对路径（如 `D:\KuGou\Processed`）；禁止修改 `AGENTS.md`、`docs/`、`scripts/`。

## 4. 验收标准
- `lib/domain/` 无任何 Flutter UI / `media_kit` 导入。
- `flutter analyze` 0 issues。
- `flutter test` 全部通过。
- `flutter build windows --debug` 成功生成 Windows 可执行文件。
