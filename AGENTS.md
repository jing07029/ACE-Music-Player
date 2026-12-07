# AGENTS.md — ACE Music Player 协作开发规范

本文件是 **ACE Music Player** 项目的唯一工程规范入口，供 Codex 及所有协作工程师在执行任务前必读并严格遵守。

## 1. 项目定位与目标
- **产品名称**：ACE Music Player（三端本地无损音乐播放器）
- **目标平台**：Windows（当前首发）、macOS、Android
- **核心功能**：
  1. 递归读取指定本地文件夹中的音频（重点支持 `.flac`、`.mp3`、`.wav`、`.aac`、`.m4a`、`.ogg`）并流畅播放。
  2. 歌词系统：支持 `.lrc` 时间轴同步滚动、点击跳转、手动导入/绑定歌词文件、关联歌词文件夹及智能模糊匹配（含酷狗命名格式 `Artist - Title-<hash>-<id>-00000000.lrc`）。
  3. 自定义壁纸：支持导入本地图片作为背景壁纸，可调节模糊度（Blur）、暗色遮罩透明度（Scrim Opacity）与专辑封面自适应取色，确保任意壁纸下文字与歌词均清晰可读。
  4. 高颜值图形界面：现代毛玻璃（Glassmorphism）+ 沉浸式播放页 + 响应式布局（桌面三栏/双栏结构，为移动端预留紧凑布局）。

## 2. 角色分工（AI 协同约定）
- **架构师 / 技术负责人（Antigravity）**：负责总体架构（`docs/ARCHITECTURE.md`）、路线图（`docs/ROADMAP.md`）、书面任务单编写（`docs/tasks/Txxx-*.md`）、Code Review、集成验收与进度推进。
- **实现工程师（Codex）**：严格按照指定的书面任务单执行编码、单元测试与局部文档更新，完成后输出清晰总结（改动文件、验证结果、已知风险）。

## 3. 技术栈与核心依赖
- **框架**：Flutter（Dart 3，Material 3）
- **状态管理**：`flutter_riverpod`
- **音频引擎**：`media_kit` + `media_kit_libs_audio`（纯音频轻量捆绑，原生支持 Windows / macOS / Android 无损 FLAC/MP3 解码）
- **音频元数据与内嵌封面**：`audio_metadata_reader`（纯 Dart 解析 FLAC Vorbis Comments/PICTURE 与 MP3 ID3/APIC）
- **文件/目录选择**：`file_selector`
- **路径与持久化**：`path_provider` + `shared_preferences` + 本地 JSON 原子读写缓存（无重型 codegen 负担，便于三端编译）
- **桌面窗口增强**：`window_manager`（仅在桌面端启用，必须通过 `PlatformService` 隔离，禁止破坏 Android 编译）

## 4. 目录结构规范
```text
lib/
  main.dart
  app.dart
  core/
    constants/        # 常量、支持的音频/歌词/图片扩展名
    platform/         # 平台能力抽象（桌面窗口、路径、权限预留）
    theme/            # 主题、毛玻璃组件样式、自适应配色
    utils/            # 字符串归一化、时间格式化、哈希工具
  domain/
    models/           # 纯 Dart 不可变模型（Track, LyricLine, LyricDocument, WallpaperConfig, PlaybackState 等）
    repositories/     # 抽象仓库接口（LibraryRepository, LyricRepository, SettingsRepository）
  data/
    scanner/          # 递归音频扫描、元数据解析、封面磁盘缓存
    lyrics/           # LRC 解析器、智能匹配器（精确/目录/酷狗哈希模糊匹配）
    storage/          # JSON 索引持久化、用户配置与壁纸持久化
  services/
    audio/            # media_kit 播放器封装、播放队列、循环/随机策略
    wallpaper/        # 壁纸导入复制、主色提取、降级处理
  presentation/
    providers/        # Riverpod StateNotifier / Notifier
    shell/            # 桌面/移动端响应式主壳层、自定义标题栏、底栏播放条
    pages/            # 曲库页、文件夹视图、沉浸式播放/歌词页、设置页
    widgets/          # 毛玻璃卡片、可滚动歌词视图、壁纸定制面板、音轨列表项
test/
  unit/               # 纯 Dart 单元测试（必须覆盖解析、匹配、队列、序列化逻辑）
  widget/             # 关键页面与组件 Widget 测试
```

## 5. 硬性编码约束
1. **严格按任务单范围开发**：每次只实现当前任务单（`docs/tasks/Txxx-*.md`）要求的内容，禁止顺手重构无关模块或擅自修改 `docs/ARCHITECTURE.md` 中的既定接口契约（若发现契约问题，在汇报中提出建议由架构师裁定）。
2. **三端兼容性红线**：
   - `domain/` 和核心算法层禁止依赖 Flutter UI 或 Windows 专属 API。
   - 任何桌面专属逻辑（如 `window_manager`、桌面快捷键）必须使用 `Platform.isWindows || Platform.isMacOS || Platform.isLinux` 或通过 `PlatformService` 封装，确保 Android 目标可编译。
   - 路径拼接一律使用 `package:path`，禁止硬编码 `\` 或用户本机绝对路径（例如 `D:\KuGou\Processed` 仅用于人工测试，绝不能写死在生产代码中）。
3. **测试与静态检查**：
   - 新增的业务逻辑必须配套编写 `test/unit/` 单元测试。
   - 只要本机 Flutter 环境可用，提交前必须运行 `flutter analyze`（零 error、零新增 warning）与 `flutter test`（全部通过）。
4. **中文与编码处理**：
   - 必须正确处理中文路径、中文文件名、中文歌名以及 UTF-8 / UTF-8 BOM / GBK（尽可能容错）歌词文件。
5. **任务汇报规范**：
   - 每次执行完毕，必须在最终输出中简明列出：① 修改/新增文件列表；② 已运行的检查与测试命令及结果；③ 遗留问题或需架构师确认的事项。
