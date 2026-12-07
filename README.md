# ACE Music Player

基于 Flutter 的 Windows / macOS / Android 三端**纯本地无损音乐播放器**（无登录、无联网、无推荐流），当前已完成 **Windows 1.0 Release**。

## 核心特性

- **本地无损音乐库**：后台 `Isolate` 递归增量扫描本地文件夹，支持 `.flac`、`.mp3`、`.wav`、`.aac`、`.m4a`、`.ogg`、`.opus`，读取元数据与 SHA-256 去重内嵌封面，`SliverList.builder` 流畅承载大曲库与文件夹分组浏览。
- **精准同步歌词与酷狗智能匹配**：支持 UTF-8 / BOM / UTF-16 / GBK 容错解码、多时间戳与双语合并、自动识别 `Lyric/` 目录与酷狗哈希后缀（同名不同歌手零误配），支持点击歌词精确 Seek 与手动导入/绑定 `.lrc`。
- **声音修饰润色（Audio DSP）**：基于 `libmpv` 原生核心滤镜链，提供一键**原声直出（Bypass）**、7 种风格预设、立体声声场扩展（`0% ~ 250%`）、虚拟空间声场、5 段图示均衡器（`60Hz ~ 14kHz`）与动态响度均衡。
- **自定义毛玻璃壁纸与纯净听歌舞台**：四层背景合成管线（500ms 交叉淡入 + 高斯模糊 + 可读性暗角遮罩 + 毛玻璃层）+ 专辑封面 HSL 动态取色；独立全画幅**纯净听歌舞台**（**极简壁纸 / 流光歌词 / 黑胶心象**三态切换、清晰通透不遮挡壁纸、鼠标静止自动隐藏 HUD、律动频谱波形与黑胶缓转）。
- **桌面端极致体验**：支持无边框自绘标题栏、一键全屏（`F11`）、窗口置顶以及完整桌面快捷键（`Space`、`←/→`、`Ctrl+←/→`、`↑/↓`、`M`、`F11`、`Esc`、`1/2/3`）。

## 文档导航

| 文档 | 内容 |
| --- | --- |
| [协作开发规范](AGENTS.md) | 工程规范、职责分工与开发约束 |
| [总体技术架构](docs/ARCHITECTURE.md) | 分层设计、模型契约与关键子系统 |
| [项目路线图](docs/ROADMAP.md) | 阶段目标与里程碑进度 |
| [协作工作流](docs/WORKFLOW.md) | 任务执行、评审与验收流程 |
| [Windows 环境搭建](docs/SETUP_WINDOWS.md) | Flutter SDK 与 Visual Studio C++ 配置指南 |

## Windows 本地运行与打包

### 前置依赖
- Flutter SDK（当前验证版本 `3.50.2` / Dart `3.14.2`），并加入 `PATH`。
- Visual Studio（安装“使用 C++ 的桌面开发”工作负载及 Windows 10/11 SDK）。

### 开发运行与验证
```powershell
flutter pub get
flutter analyze
flutter test
flutter run -d windows
```

### 构建独立 Windows Release 成品
```powershell
flutter build windows --release
```
构建产物位于 `build/windows/x64/runner/Release/`，可直接运行其中的 `ace_music_player.exe`（分发时需保留同目录的 `data/` 文件夹与 `.dll` 运行库）。
