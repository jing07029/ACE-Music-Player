# ACE Music Player

基于 Flutter 的 Windows / macOS / Android 三端本地无损音乐播放器，当前首发 Windows。项目目前处于仓库初始化阶段，以下为规划中的核心能力。

## 核心特性

- **本地无损音乐库**：递归扫描本地文件夹，支持 FLAC、MP3、WAV、AAC、M4A、OGG、OPUS 等音频格式，读取元数据与内嵌封面。
- **同步歌词**：支持 `.lrc` 时间轴同步滚动、点击跳转、手动导入与绑定，以及歌词文件夹智能匹配（含酷狗命名格式）。
- **自定义毛玻璃壁纸**：导入本地图片，调节模糊度与暗色遮罩，结合专辑封面自适应取色，兼顾沉浸感与文字可读性。
- **三端统一架构**：使用 Flutter（Dart 3、Material 3）与 Riverpod 构建界面和状态管理，由 `media_kit` 提供音频播放；桌面能力通过 `PlatformService` 隔离，为 macOS 与 Android 扩展预留边界。

## 文档导航

| 文档 | 内容 |
| --- | --- |
| [协作开发规范](AGENTS.md) | 工程规范、职责分工与开发约束 |
| [总体技术架构](docs/ARCHITECTURE.md) | 分层设计、模型契约与关键子系统 |
| [项目路线图](docs/ROADMAP.md) | 阶段目标与交付计划 |
| [协作工作流](docs/WORKFLOW.md) | 任务执行、评审与验收流程 |

## Windows 本地开发

### 前置依赖

- Flutter SDK（包含 Dart 3），并将 Flutter 命令加入 `PATH`。
- Visual Studio，安装“使用 C++ 的桌面开发”工作负载及对应 Windows SDK。此处指 Visual Studio 开发工具。

### 后续运行方式（占位）

当前仓库尚未创建 Flutter 应用工程。待后续任务完成工程初始化并配置依赖后，可在项目根目录执行：

```powershell
flutter doctor
flutter pub get
flutter run -d windows
```

后续开发验证使用 `flutter analyze` 与 `flutter test`；具体工程初始化与平台启用步骤以书面任务单为准。
