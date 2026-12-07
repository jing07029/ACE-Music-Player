# T001 — Flutter 三端工程骨架与 Clean Architecture 目录初始化

- **阶段**：阶段 0（工程脚手架）
- **前置条件**：本机已安装 Flutter SDK 与 Visual Studio C++ 桌面开发工具（`flutter doctor` Windows 项通过）
- **执行方**：Codex
- **验收方**：架构师（Antigravity）

## 1. 任务目标
在仓库根目录初始化支持 `windows,macos,android` 的 Flutter 工程骨架，建立符合 `docs/ARCHITECTURE.md` 的分层目录与基础暗色毛玻璃启动壳，确保 Windows 端可成功编译启动且单元测试通过。

## 2. 具体要求
1. **初始化 Flutter 工程**（保留已有的 `AGENTS.md`、`README.md`、`docs/`、`scripts/`、`.gitignore`）：
   - 支持平台：`windows`、`macos`、`android`。
   - 包名/应用名：`ace_music_player` / 显示名 `ACE Music Player`。
2. **配置 `pubspec.yaml` 核心依赖**：
   - `flutter_riverpod`
   - `media_kit`
   - `media_kit_libs_audio`
   - `audio_metadata_reader`
   - `file_selector`
   - `path_provider`
   - `path`
   - `shared_preferences`
   - `window_manager`
3. **搭建 `lib/` 分层目录与最小可运行代码**：
   - `lib/main.dart`：初始化 `WidgetsFlutterBinding`、`MediaKit.ensureInitialized()` 与 `PlatformService.initWindow()`，外层包裹 `ProviderScope`。
   - `lib/app.dart`：`MaterialApp`（Material 3 暗色主题、中文字体回退优化）。
   - `lib/core/platform/platform_service.dart`：仅在桌面端调用 `window_manager` 设置标题 `ACE Music Player`、默认尺寸 `1180x740`、最小尺寸 `920x620`，移动端自动跳过。
   - `lib/core/constants/supported_formats.dart`：定义支持的音频、歌词、壁纸图片扩展名常量。
   - `lib/presentation/shell/app_shell.dart`：干净的初始主界面壳（左侧导航栏：全部音乐 / 文件夹 / 歌词 / 壁纸设置；主区空态引导“选择音乐文件夹”；底部播放条占位）。
4. **测试与静态检查**：
   - 在 `test/widget/app_smoke_test.dart` 编写基础冒烟 Widget 测试（验证 `AceMusicPlayerApp` 能正常渲染主界面）。
   - 运行 `flutter analyze` 与 `flutter test` 确保全部通过。
   - 运行 `flutter build windows --debug` 验证 Windows 端可编译。

## 3. 范围限制
- 本任务聚焦工程骨架与可运行基础壳，不要提前实现音频扫描、LRC 解析或壁纸导入细节（将在 `T002 ~ T005` 分别完成）。
- 不要硬编码任何本机绝对路径。

## 4. 验收标准
- `flutter analyze` 0 issues。
- `flutter test` 全部通过。
- `flutter build windows --debug` 成功生成 Windows 可执行文件。
