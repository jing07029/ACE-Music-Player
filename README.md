# ACE Music Player

基于 Flutter 打造的 Windows / Android / macOS **纯本地无损音乐播放器**（**零登录、零联网、零广告、零推荐流**），当前已正式发布 **v1.0.0（Windows + Android 双端可用）**。

## 核心特性

- **本地无损曲库与歌单管理**：后台 `Isolate` 递归增量扫描本地文件夹，支持 `.flac`、`.mp3`、`.wav`、`.aac`、`.m4a`、`.ogg`、`.opus`；内置本地歌单创建、6 维排序、手动重排与批量管理。
- **离线智能本地搜索**：支持自由空格多词跨字段检索、繁简中文互通、中文全拼与声母首字母匹配（如 `zjl` / `qt` / `zjl 晴天`）、去标点紧凑匹配、拼写容错、相关性排序与关键词精准高亮（包括拼音首字母高亮对应汉字），100% 离线运行。
- **Hi-Fi 音频引擎（Windows & Android）**：
  - **Windows 高精共享无损（默认）**：原生调用 `IAudioClient::GetMixFormat()` 探测声卡真实混音采样率，应用内以 **128-tap 64-bit `dblp` Kaiser 重采样 + 三角抖动** 精准匹配系统格式，并预留 `-0.6 dB` 余量避开 Windows `CAudioLimiter` 限幅失真，与其他软件 100% 和平共存；
  - **Windows 手动 WASAPI 独占直通（可选）**：逐位原生采样率直通 DAC，支持实时信号路径诊断面板、可选安全软件音量（无硬件音量端点自动 dB 补偿）及切回共享时彻底销毁释放独占句柄并原位续播；
  - **10 段 ISO 倍频程参量均衡器**：`31Hz ~ 16kHz` 双精度浮点滤波、8 套预设与动态响度均衡（ReplayGain）。
- **同步滚动歌词与酷狗智能匹配**：容错解码 UTF-8 / BOM / UTF-16 / GBK，支持多时间戳与双语歌词、同目录与 `Lyric/` 酷狗哈希命名智能匹配、点击歌词精确 Seek 及手动导入/解绑 `.lrc`。
- **自定义毛玻璃壁纸与纯净听歌舞台**：支持自定义壁纸与专辑封面取色、模糊度/暗色遮罩实时调节；全画幅**纯净听歌舞台**提供**极简壁纸 / 流光歌词 / 黑胶心象**三种风格，并支持手机端左右滑切歌与下拉退出。
- **Windows 桌面增强**：无边框自绘标题栏、系统托盘（彻底停音退出无残音）、最小化可选切换流光圆角**桌面悬浮窗**（支持滚轮调音、仅贴桌面底层不遮挡他软，且绝不因最小化其他软件而误弹）。
- **Android 原生体验**：零 `INTERNET` 权限纯离线 APK、原生 Kotlin SAF 目录选择与常见本机音乐目录一键扫描、前台媒体通知栏/锁屏封面控制、来电音频焦点闪避与拔耳机自动暂停、全面屏沉浸与标准 Adaptive Icon（适配 ColorOS / OneUI / MIUI / Pixel 等主流桌面图标规范）。

## 下载与使用（v1.0.0）

前往 [Releases](https://github.com/jing07029/ACE-Music-Player/releases) 下载对应平台包：
- **Windows x64**：下载 `ACE-Music-Player-v1.0.0-windows-x64.zip`，解压后直接双击 `ace_music_player.exe` 运行。
- **Android 手机**：现代 64 位手机推荐下载精简版 `ACE-Music-Player-v1.0.0-android-arm64.apk`（通用多架构设备可下 `android-universal.apk`）。

## 文档导航

| 文档 | 内容 |
| --- | --- |
| [协作开发规范](AGENTS.md) | 工程规范、职责分工与开发约束 |
| [总体技术架构](docs/ARCHITECTURE.md) | 分层设计、模型契约与关键子系统 |
| [项目路线图](docs/ROADMAP.md) | 阶段目标与里程碑进度 |
| [协作工作流](docs/WORKFLOW.md) | 任务执行、评审与验收流程 |
| [Windows 环境搭建](docs/SETUP_WINDOWS.md) | Flutter SDK 与 Visual Studio C++ 配置指南 |

## 本地开发与构建

```powershell
# 获取依赖与静态检查、全量测试
flutter pub get
flutter analyze
flutter test

# Windows Release 构建
flutter build windows --release

# Android Release APK 构建
flutter build apk --release --target-platform android-arm64 --split-per-abi
flutter build apk --release
```
