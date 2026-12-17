# T023 — 歌词、壁纸、搜索交互与 Android 13–16 SAF/横分屏修复

## 1. 背景与目标
本任务单承接 `T022`，完成 `T021` 审计报告 A 方案的剩余 9 项修复（对应 `P1-04`、`P1-06`、`P2-08`、`P2-09`、`P2-10`、`P2-11`、`P2-12`、`P2-13`、`P3-01`），重点加固歌词匹配与绑定安全性、壁纸解码校验与旧副本清理、搜索输入法清除一致性，以及 Android 13–16 实机 SAF 歌词读取与横屏/分屏软键盘不溢出。

> 严格遵循 `AGENTS.md`：只修改与下述项目直接相关的文件；坚持纯本地离线无损定位（严禁新增任何网络权限或联网代码）。

---

## 2. 详细需求与验收标准

### 2.1 `[P1-06]` 选择歌词文件期间切歌，防止把歌词绑错到另一首歌
- 涉及文件：
  - `lib/presentation/pages/lyrics_page.dart`
  - `lib/presentation/providers/lyric_provider.dart`
- 修复要求：
  1. 在 `LyricsPage` 点击导入/绑定歌词按钮打开文件选择器**之前**，先捕获当前曲目 ID：`final targetTrackId = playback.currentTrack?.id;`；若为空直接返回。
  2. `LyricNotifier.importAndBindLyric(String filePath, {String? targetTrackId})` 与 `clearCustomLyric({String? targetTrackId})` 接收并优先使用调用方捕获的 `targetTrackId`（未传时兼容退回 `_track?.id`）。
  3. 进入 `_serialize` 后，先校验 `targetTrackId` 仍存在于 `libraryProvider.index.tracks`（或仍为当前播放曲目）；若目标曲目已被删除，取消绑定并给出清晰错误提示（不覆盖当前正在播放的另一首歌）。
  4. 写入 `updateTrackCustomLyric(targetId, filePath)` 后：
     - 若此时当前播放的仍是 `targetId`，照常刷新展示该绑定歌词并提示「已绑定歌词文件」；
     - 若选择文件期间已经切到了别的歌，**不得**用旧歌的歌词覆盖当前正在播放的新歌歌词界面，仅保留当前新歌的歌词状态并可提示「已为原曲目绑定歌词文件」。

### 2.2 `[P2-08]` 空歌词或超范围时间戳不得阻断正常候选歌词回退
- 涉及文件：
  - `lib/data/lyrics/lrc_parser.dart`
  - `lib/data/lyrics/lyric_matcher.dart`
- 修复要求：
  1. `parseLrc()` 解析时间戳时，将 `int.parse` 替换为 `int.tryParse` 并做安全范围校验（例如分钟数超过 `99999` 或解析为 `null` 时跳过该无效时间戳，而不是抛出异常导致整份文件解析失败；其余合法行仍正常保留）。
  2. `LyricMatcher.resolveForTrack()` 中：
     - `tryLoad(...)` 除捕获 `FileSystemException` 外，还应捕获 `FormatException`，避免单个损坏文件阻断候选查找；
     - 任何解析结果若 `document.lines.isEmpty`（空歌词文件、仅标签无歌词行、或全部时间戳非法），视为无效候选返回 `null`，继续尝试下一优先级候选（包括内嵌歌词为空时也继续尝试外部 `.lrc` 文件；仅手动绑定显式文件时，若为空可按容错处理或回退）。

### 2.3 `[P2-09]` 暂停状态下手动滚歌词，3.5 秒超时后可靠回到当前行
- 涉及文件：`lib/presentation/widgets/synced_lyrics_view.dart`
- 修复要求：
  - `_manualScroll()` 的 3.5 秒定时器触发后，除置 `_following = true` 外，如果 `mounted`，直接执行滚动回到当前行（或调用 `_scheduleFollow()` 同时显式调用 `WidgetsBinding.instance.scheduleFrame()`），确保即使播放器处于暂停且界面无任何新帧产生时也能准时平稳滚回当前高亮行。

### 2.4 `[P2-10]` 中文输入法组合态点击无结果区「清除搜索」同步清空输入框
- 涉及文件：`lib/presentation/pages/library_page.dart`
- 修复要求：
  - 让输入框右侧清除按钮与无结果空态区的「清除搜索」按钮共用显式清除机制（例如在 `_LibrarySearch` 中支持 `clearNonce` 参数或共享清除动作）：当用户点击任一「清除搜索」按钮时，无论当前是否处于 IME 组合态（`isComposingRangeValid == true`），都立刻执行 `_controller.value = TextEditingValue.empty` 并同步清空 `libraryProvider` 的 `searchQuery`；同时保留正常输入期间对 `isComposingRangeValid` 的保护，不影响拼音选词。

### 2.5 `[P2-11]`、`[P2-12]` & `[P3-01]` 壁纸解码校验 + 旧托管副本自动清理 + 流式导入与体积保护
- 涉及文件：
  - `lib/services/wallpaper/wallpaper_service.dart`
  - `lib/presentation/providers/wallpaper_provider.dart`
- 修复要求：
  1. **`[P3-01]` 流式哈希拷贝与体积上限**：
     - `importWallpaper(sourceFilePath)` 检查文件大小，超过上限（默认 `30 * 1024 * 1024` 字节即 30 MB，可通过构造函数参数覆写方便测试）直接抛出 `ArgumentError('图片文件过大（超过 30 MB），请选择较小的图片')`。
     - 使用流式读取计算 SHA-256（`await sha256.bind(source.openRead()).first`），避免重复整文件常驻缓冲，拷贝到目标托管目录时使用 `writeFileAtomically` 保证原子性。
  2. **`[P2-11]` 提交前解码校验**：
     - 在 `importWallpaper` 落盘前（或返回前），校验图片确实可被解码（默认使用 `ui.instantiateImageCodec(..., targetWidth: 32, targetHeight: 32)` + `getNextFrame()` 并正确释放 `Image` 与 `Codec`；支持在 `DefaultWallpaperService` 构造函数中注入可选 `imageValidator` 回调以方便纯 Dart 单元测试）。
     - 若图片截断或损坏无法解码，清理临时文件并抛出清晰错误（如 `FormatException('图片文件已损坏或无法解码')`），**绝不**写入无效壁纸配置，也**不**提示「壁纸已导入」。
  3. **`[P2-12]` 自动清理被替换的旧托管壁纸副本**：
     - 在 `WallpaperNotifier.importCustomWallpaper` 中，记录切换前的 `previousPath = state.config.imagePath`。
     - 新壁纸配置成功落盘且无错误，且 `previousPath != null && previousPath != newPath` 时，安全调用 `service.deleteWallpaperFile(previousPath)` 清理旧的托管壁纸副本（并移除 `_colors[previousPath]` 缓存条目）。

### 2.6 `[P1-04]` Android 13–16 SAF 持久授权读取 `.lrc` 歌词与受限目录支持
- 涉及文件：
  - `android/app/src/main/kotlin/com/example/ace_music_player/AndroidStorageBridge.kt`
  - 新增 `lib/core/platform/android_saf_storage.dart`
  - `lib/core/platform/local_file_picker.dart`
  - `lib/data/lyrics/lyric_matcher.dart`
  - `lib/data/lyrics/lyric_repository_impl.dart`
  - `lib/presentation/providers/lyric_provider.dart`
  - `lib/data/scanner/music_library_scanner.dart`（如有需要补充 SAF 子目录识别）
- 架构设计与修复要求：
  1. **Android 原生桥（`AndroidStorageBridge.kt`）**：
     - 用户通过 `ACTION_OPEN_DOCUMENT_TREE` 授权目录并调用 `takePersistableUriPermission(uri, FLAG_GRANT_READ_URI_PERMISSION)` 后，即使当前目录对裸 `File(path).canRead()` 返回 `false`（例如仅授 `READ_MEDIA_AUDIO` 的 Android 13–16 共享目录或纯歌词目录），只要 `resolveTreePath(uri)` 成功且系统允许 SAF 遍历，也应正常返回该目录路径（并在 `pickDirectoryPath` 中支持区分普通目录选择与歌词目录选择，不因未授 `READ_MEDIA_AUDIO` 阻断纯歌词目录 SAF 授权）。
     - 在 `ace_music_player/android_storage` 通道新增两个只读 SAF 方法：
       - `listSafLyrics(arguments: { "directoryPath": String, "recursive": Boolean })`：遍历 `contentResolver.persistedUriPermissions` 中具备读权限的 tree URI，找到 `resolveTreePath(treeUri)` 是 `directoryPath` 本身或其父目录的授权树，通过 `DocumentsContract` 定位到对应子目录，列举其中（可选递归）所有 `.lrc` 文档，返回 `List<Map<String, String>>`（每项含 `uri`、`name`、`virtualPath`）。
       - `readSafFileBytes(arguments: { "uri": String })`：校验 URI 为 `content://`，通过 `contentResolver.openInputStream(uri)` 安全读取字节（上限 5 MB 防止 OOM）并返回 `ByteArray`。
  2. **Dart 侧抽象与集成（`android_saf_storage.dart`）**：
     - 定义纯接口 `AndroidSafStorage`（`listLyrics(String directoryPath, {bool recursive = true})` 返回 `List<SafLyricEntry>`、`readBytes(String contentUri)` 返回 `Uint8List?`），桌面端默认空实现（零开销、不破坏 Windows/macOS/测试）。
     - `LyricMatcher` 注入可选 `AndroidSafStorage?`：在 `_collect` 时合并裸文件系统 `.lrc` 与 SAF 枚举到的 `.lrc`（按归一化虚拟路径/文件名去重，避免开启“所有文件访问”时重复出现），匹配评分时使用 `SafLyricEntry.name` / `virtualPath` 保持与酷狗/同名匹配规则 100% 一致，加载时传 `content://` URI 给 `loadFromFile`。
     - `LyricRepositoryImpl.loadFromFile(path)` 当检测到 `path.startsWith('content://')` 时，通过 `AndroidSafStorage.readBytes(path)` 读取字节并交给 `decodeLrcBytes` + `parseLrc`。
     - `LyricNotifier.addLyricDirectory(directoryPath)` 在 Android 上如果该目录受 SAF 授权可读（即使 `Directory(path).exists()` 不可裸读），也允许加入歌词目录并立即触发 `reloadCurrent()`。
  3. **严禁破坏 `media_kit` 播放与零网络权限红线**：保持 `AndroidManifest.xml` 零 `INTERNET` 权限不变。

### 2.7 `[P2-13]` Android 横屏/分屏唤起软键盘时主界面不纵向溢出
- 涉及文件：
  - `lib/presentation/shell/app_shell.dart`
  - `lib/presentation/pages/library_page.dart`（如头部或过滤栏在极低高度下需要紧凑/可滚）
- 修复要求：
  1. 在 `AppShell` 的 `LayoutBuilder` 中，结合 `constraints.maxHeight` 与 `MediaQuery.viewInsetsOf(context).bottom` 判断是否处于**移动端紧凑高度/软键盘弹出态**（例如 `!desktop && (constraints.maxHeight < 420 || (keyboardOpen && constraints.maxHeight < 520))`）。
  2. 当处于该状态时：
     - 自动收起底部 `PlaybackBar` 与 `_compactNavBar()`（软键盘关闭后立即恢复），为输入和列表释放空间；
     - 若可用高度进一步受限（如 `< 300`），同步收起顶部固定页头标题栏（`_labels[_selectedIndex]` + `Divider`），彻底消除横屏或分屏弹键盘时的 `RenderFlex overflow` 异常。
  3. 编写 Widget 测试覆盖窄低高度（如 `800×320` 模拟横屏弹键盘、`360×260` 模拟分屏弹键盘）在曲库页搜索不发生任何 `FlutterError` / overflow！

---

## 3. 测试与验证要求
1. 必须补充针对性单元测试与 Widget 测试：
   - `P1-06`：导入歌词文件期间切到另一首歌，歌词绑定准确写入原曲目 ID，且不覆盖当前新歌的歌词展示。
   - `P2-08`：超范围分钟数时间戳（如 `[999999999999999999999:00]`）不崩溃且保留同行/其余合法行；同名空 `.lrc` 不阻断歌词目录有效候选回退。
   - `P2-09`：暂停状态下手动滚离当前歌词行，3.5 秒后无新播控事件时也能恢复滚动回当前行。
   - `P2-10`：处于 IME 组合态（`TextRange(start: 0, end: 2)`）时点击无结果区「清除搜索」，输入框文本、组合态与搜索结果同步清空。
   - `P2-11` / `P2-12` / `P3-01`：损坏图片导入失败且不覆写当前壁纸、不提示成功；连续导入壁纸 B 后旧托管壁纸 A 被清理；超过体积上限的文件被明确拒绝。
   - `P1-04`：使用 Fake `AndroidSafStorage` 覆盖“裸文件系统无 `.lrc`，SAF 树返回 `.lrc` 并经 `content://` 读取与酷狗模糊匹配成功”的完整链路，以及 `AndroidStorageBridge` 路径/URI 边界。
   - `P2-13`：移动端横屏/分屏低高度（含模拟 `viewInsets.bottom > 0`）打开曲库搜索零 overflow 异常。
2. 必须确保静态分析零警告、所有单测与 Widget 测试通过、Android Kotlin 代码编译无语法错误。
