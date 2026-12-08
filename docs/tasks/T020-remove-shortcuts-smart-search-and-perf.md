# T020 — 移除全部键盘快捷键（保障输入法零干扰）、升级本地智能搜索与程序性能优化

- **所属阶段**：阶段 4+ 体验与性能精打磨（Windows / 通用层）
- **指派对象**：Codex（默认模型 `gpt-6.2-sol`）
- **前置提交**：`a216c6f`（已预装纯 Dart 离线拼音库 `pinyin: ^3.3.0`，零联网、零原生依赖）
- **对应用户需求**：
  1. 删除快捷键功能（原 `CallbackShortcuts` 会直接吞噬 `Space`、`M`、方向键、`1/2/3` 等按键导致输入框无法打空格或打字），并全面检查确认不会干扰中文输入法（IME）。
  2. 升级本地搜索功能：完全支持空格分词，借鉴网易云音乐 / 酷狗音乐实现纯本地智能匹配（繁简互通、拼音全拼、拼音首字母、去空格/标点容错、拼写模糊容错、相关性排序与关键词高亮）。
  3. 进行一轮不改变任何既有功能的程序性能优化（图片按尺寸解码、消除播放期高频整页重绘、轻量化频谱与搜索索引缓存）。

---

## 1. 必须实现的改造清单

### 1.1 彻底删除全部键盘快捷键 + 输入法（IME）零干扰保障
1. **`lib/presentation/shell/app_shell.dart`**：
   - 删除 `CallbackShortcuts`、`_shortcuts()`、`_isTextInputFocused()` 及未使用的 `package:flutter/services.dart` 导入。
   - 移除仅服务于全局快捷键的顶层 `FocusScope(child: Focus(autofocus: true, ...))` 包裹，避免根焦点干扰输入框焦点与输入法。
   - 侧边栏退出全屏文案从 `'退出全屏 (Esc)'` 改为 `'退出全屏'`。
2. **`lib/presentation/pages/pure_listening_page.dart`**：
   - 删除 `CallbackShortcuts`、`_shortcuts(...)`、未使用的 `LogicalKeyboardKey` / `services.dart` 导入，以及顶层 `Focus(autofocus: true)` 包裹。
   - 顶栏返回按钮文案统一为 `'返回'`（去除 `(Esc)`），全屏按钮 tooltip 改为 `'退出全屏'` / `'全屏'`（去除 `(F11)`）。
3. **`lib/presentation/pages/settings_page.dart`**：
   - 删除整块 `SHORTCUTS // 键盘快捷键` 卡片。
   - 全屏模式副标题去除 `'F11 · '` 前缀，改为 `'全屏时隐藏标题栏与窗口按键，保留切歌与播放控制'`。
4. **修复输入框 IME 组合态破坏问题（`lib/presentation/pages/library_page.dart`）**：
   - 检查 `_LibrarySearchState.didUpdateWidget`：当前 `if (_controller.text != widget.query) _controller.text = widget.query;` 会在外部刷新时清空 `TextEditingValue.composing` 导致中文输入法选词中断。
   - 改为：若 `_controller.value.isComposingRangeValid` 为 `true`，**严禁**覆盖 `_controller`；仅在非组合态且 `_controller.text != widget.query` 时通过 `_controller.value = TextEditingValue(text: widget.query, selection: TextSelection.collapsed(offset: widget.query.length))` 安全同步。
   - 同样检查 `lib/presentation/pages/playlists_page.dart` 与其他所有 `TextField`，确保没有任何快捷键拦截、焦点抢占或 `composing` 覆盖，并验证 `windows/runner/` 中无任何 `WM_KEY*` / `WM_CHAR` / `WM_IME_*` 拦截且 `main.cpp` 正常执行 `TranslateMessage`。
5. **全仓校验**：`lib/` 中不再存在任何 `CallbackShortcuts`、`ShortcutActivator` 或 `LogicalKeyboardKey`。

### 1.2 本地智能搜索全面升级（纯本地零联网，使用已安装的 `pinyin: ^3.3.0`）
1. **重构 `lib/core/utils/library_query.dart`**（保持 `filterAndSortTracks` 签名向后兼容）：
   - 利用 `package:pinyin/pinyin.dart`（`ChineseHelper.convertToSimplifiedChinese`、`PinyinHelper.getPinyin`、`PinyinHelper.getShortPinyin`）实现多层本地智能匹配引擎：
     - **文本归一化**：
       - 全角转半角（ASCII 范围 `0xFF01..0xFF5E` 及全角空格 `0x3000`）；
       - 繁体转简体（`ChineseHelper.convertToSimplifiedChinese`，支持繁搜简、简搜繁）；
       - 小写化 + 常见拉丁重音折叠（如 `áàâäãå→a`、`éèêë→e`、`íìîï→i`、`óòôöõ→o`、`úùûü→u`、`ñ→n`、`ç→c`）；
       - 生成保留分词的规范化串与去标点/去空格的紧凑串（使 `"taylorswift"` 命中 `"Taylor Swift"`、`"dont"` 命中 `"Don't"`、`"daylight"` 命中 `"Day-Light"`）。
     - **自由空格与多关键词跨字段检索**：
       - 支持任意空格分隔多词（如 `"周杰伦 晴天"`、`"zjl 晴天"`、`"jay flac"`、`"taylor love"`），每个词均可独立命中歌名/歌手/专辑/文件夹/文件名/格式中的任意字段；
       - 整句短语（含空格，如 `"love story"`）匹配获得更高加分。
     - **中文全拼 + 声母首字母智能匹配**：
       - 对每首曲目的歌名、歌手、专辑预计算简体全文、无音调全拼（无空格与带空格）、拼音首字母（`getShortPinyin`）；
       - 例：`"zjl"` → `"周杰伦"`，`"qt"` → `"晴天"`，`"zhoujielun"` → `"周杰伦"`，`"zjl qt"` → `"周杰伦 - 晴天"`，`"yq"` → `"夜曲"`。
     - **模糊容错与有序子序列匹配**：
       - 对长度 `>= 4` 的拉丁/数字词，若未直接子串命中，按词元或滑窗检查 Damerau-Levenshtein 编辑距离 `<= 1`（例如 `"dayligt"` / `"dyalight"` 命中 `"Daylight"`、`"beethovn"` 命中 `"Beethoven"`）；
       - 对长度 `>= 3` 的紧凑查询词，支持有序子序列匹配（例如 `"dylt"` 命中 `"Daylight"`），给予最低档匹配分避免干扰精确结果。
     - **相关性评分排序**：
       - 当 `query.trim().isEmpty` 时，100% 保持原 `LibrarySortConfig` 排序逻辑不变；
       - 当 `query.trim().isNotEmpty` 时，按相关性总分降序排列（歌名精确 > 歌名前缀 > 歌名包含 > 歌手精确/前缀/包含 > 拼音全拼/首字母匹配 > 专辑/文件夹/文件名匹配 > 模糊容错），同分时再按 `LibrarySortConfig` 与路径稳定排序。
     - **索引缓存与结果缓存**：
       - 按曲目元数据指纹缓存每首 `Track` 的预处理索引（全拼/首字母/简体/紧凑串），避免每次按键或页面重建重复跑拼音转换；
       - 提供轻量结果缓存（按 `tracks` 引用/长度、`query`、`folderName`、`sort` 命中直接返回），且不暴露可变内部列表。
     - **高亮辅助工具**：
       - 导出纯 Dart 函数 `findSearchHighlightRanges(String text, String query)` 返回 `List<({int start, int end})>`（已合并重叠区间，安全处理大小写、全半角与繁简映射，不越界），供曲库列表高亮命中的歌名/歌手片段。
2. **升级 `lib/presentation/pages/library_page.dart` 搜索交互**：
   - 搜索框 `hintText` 升级为 `'搜索歌名 / 歌手 / 专辑 / 拼音首字母（支持空格分词）'`；
   - 搜索态显示匹配数量（如 `'找到 12 / 378 首'`）；
   - 曲目列表项的歌名与歌手在搜索态下使用 `Text.rich` + `findSearchHighlightRanges` 做克制的主题色高亮；
   - 搜索无结果时展示简洁友好的空状态提示和「清除搜索」按钮。

### 1.3 程序性能优化（严格保持零功能/视觉回归）
1. **图片按显示尺寸解码（大幅降低内存与滚动解码卡顿）**：
   - `library_page.dart` `_Cover`（40px）：`cacheWidth: 96, cacheHeight: 96, filterQuality: FilterQuality.medium`；
   - `playback_bar.dart`（44px）：`cacheWidth: 96, cacheHeight: 96, filterQuality: FilterQuality.medium`；
   - `desktop_mini_widget.dart`：`ResizeImage(FileImage(File(coverPath)), width: 128)`；
   - `lyrics_page.dart`（封面图）：`cacheWidth: 480, cacheHeight: 480`；
   - `pure_listening_page.dart` `_cover`：`cacheWidth: (size * 2).round().clamp(96, 512)`；
   - `rhine_disc_case.dart`：`cacheWidth: 512, cacheHeight: 512`；
   - `wallpaper_studio_page.dart`（预览图）：`cacheWidth: 640`；
   - `wallpaper_backdrop.dart`：
     - `WallpaperMode.currentCoverBlur`：`cacheWidth: 512`（模糊后视觉完全一致，大幅降低显存与 blur GPU 开销）；
     - `WallpaperMode.customImage`：清晰壁纸模式 `cacheWidth: 2560`，常规模糊模式（`blur > 0.1`）`cacheWidth: 1280`，非模糊普通模式 `cacheWidth: 1920`。
2. **消除播放期高频 `positionStream` 引发的整页重建**：
   - **`lib/presentation/pages/lyrics_page.dart`**：
     - 停止直接 `ref.watch(playbackProvider.select((s) => s.position.inMilliseconds))`；改为仅监听当前高亮行号 `activeIndex`（`playbackProvider.select((s) => document?.activeLineIndexAt(s.position.inMilliseconds) ?? -1)`）！
     - 停止 `ref.watch(libraryProvider)` 全量监听，改为 `libraryProvider.select(...)` 只查询当前曲目的 `customLyricPath`！
     - 这样歌词页仅在切行（每 3–5 秒一次）或换歌时重建，而非每秒 10 次！
   - **`lib/presentation/widgets/playback_bar.dart`**：
     - 外层停止 `ref.watch(playbackProvider)` 全量订阅，改用细粒度 `.select(...)` 仅监听低频状态（`currentTrack`、`isPlaying`、`duration`、`mode`、`volume`、`isMuted`、`errorMessage`）；
     - 将进度条 `PrecisionBar`、当前时间文本与 `AudioSpectrumBars` 下沉到局部 `Consumer`（只 `.select((s) => s.position)`），并用 `RepaintBoundary` 包裹底栏与频谱区域，彻底避免 `BackdropFilter` 被高频进度刷新连带重绘。
   - **`lib/presentation/pages/pure_listening_page.dart`**：
     - 停止顶层 `ref.watch(playbackProvider)` 全量订阅导致每 100ms 重建整页 `WallpaperBackdrop` + 顶栏 + 全部歌词行！
     - 拆分为低频外层（`currentTrack`、`isPlaying`、`duration`、`mode`、`volume`、`isMuted`、`errorMessage`）+ 局部 `Consumer` 叶子（进度条与时间、频谱、黑胶旋转、以及仅订阅 `activeIndex` 的歌词视图/极简单行歌词）。
3. **轻量化 `AudioSpectrumBars` 与 `SyncedLyricsView` 渲染**：
   - `lib/presentation/widgets/audio_spectrum_bars.dart`：用 `RepaintBoundary` + 单一 `CustomPaint` 绘制全部频谱柱（保留 `barCount`、`height`、`color`、`isPlaying`、`positionMs`、`seedKey` 属性与相同视觉尺寸/圆角/配色，不再每根柱子挂载独立 `AnimatedContainer` Ticker）。
   - `lib/presentation/widgets/synced_lyrics_view.dart`：歌词滚动容器外包 `RepaintBoundary`。

---

## 2. 测试与验收标准（必须全部通过）

1. **新增 / 更新单元测试**：
   - `test/unit/library_query_test.dart`：
     - 保留原有 6 维排序与基本多词搜索断言；
     - 新增测试覆盖：
       - 带空格多关键词跨字段搜索（如 `"周杰伦 晴天"`）及去空格/标点匹配（`"taylorswift"` → `"Taylor Swift"`、`"dont"` → `"Don't"`）；
       - 繁简中文互通（`"周杰伦"` ↔ `"周杰倫"`、`"爱"` ↔ `"愛"`）；
       - 拼音全拼与首字母匹配（`"zjl"`、`"qt"`、`"zhoujielun"`、`"zjl qt"`）；
       - 拼写 1 步容错（`"dayligt"` → `"Daylight"`）与有序子序列匹配；
       - 相关性排序（歌名精确命中排在歌手/模糊命中之前）；
       - `findSearchHighlightRanges` 区间准确性与越界安全；
       - 搜索索引缓存一致性（曲库变更后结果准确更新）。
2. **更新 Widget 测试**：
   - `test/widget/settings_page_test.dart`：删除旧的快捷键测试断言，验证设置页不再展示「键盘快捷键」卡片，且按 `Space`、`M`、方向键、`F11`、`Esc` 不再触发全局播放/静音/全屏拦截。
   - `test/widget/pure_listening_page_test.dart`：删除旧的 `1/2/3/Space/Esc` 快捷键断言，验证顶栏显示简洁 `'返回'` 且点击按钮/手势均正常工作。
   - `test/widget/library_management_test.dart`（或新增输入法与搜索测试）：
     - 验证在搜索框中输入包含空格、字母 `m`、数字 `1/2/3`、中英文拼音（含 `TextEditingValue` 带有效 `composing` 组合区间时外部触发刷新不被清空），空格与按键全部正常进入输入框、搜索结果正确更新且展示关键词高亮与匹配计数！
3. **命令校验（必须全部零报错通过）**：
   - `dart format lib/ test/`
   - `flutter analyze`（0 issues）
   - `flutter test`（全部通过）
   - `lib/domain/` 纯净性检查通过
   - 核查 `lib/` 中零 `CallbackShortcuts` / `ShortcutActivator` / `LogicalKeyboardKey` 残留
   - `git diff --check` 无空白问题
4. **交付报告**：在 `docs/tasks/reports/T020-remove-shortcuts-smart-search-and-perf-report.md` 输出精简验收报告。
