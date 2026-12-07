# T000 — 仓库初始化与 Codex 协同联调任务

- **阶段**：阶段 0（协作联调）
- **执行方**：Codex
- **验收方**：架构师（Antigravity）

## 1. 任务目标
验证架构师与 Codex 的本地协同闭环，并补齐项目仓库的基础工程文件（`README.md` 与 `.gitignore`）。

## 2. 具体要求
1. **新建 `.gitignore`**：
   - 覆盖标准 Flutter / Dart / Windows / macOS / Android 构建产物与缓存（如 `.dart_tool/`、`build/`、`.flutter-plugins*`、`.packages`、`windows/flutter/ephemeral/`、`macos/Flutter/ephemeral/`、`android/.gradle/`、`*.iml`、`.idea/`、`.DS_Store`、`Thumbs.db`）。
   - 保留 `docs/`、`scripts/` 与 `AGENTS.md`，不要忽略这些目录。
2. **新建 `README.md`**（中文为主，结构清晰美观）：
   - 简明介绍 **ACE Music Player**（Windows / macOS / Android 三端本地无损音乐播放器，当前首发 Windows）。
   - 列出核心特性：本地文件夹无损音乐扫描播放、`.lrc` 同步滚动歌词与手动/智能匹配、自定义毛玻璃壁纸、三端统一 Flutter + `media_kit` 架构。
   - 给出文档导航链接：`AGENTS.md`、`docs/ARCHITECTURE.md`、`docs/ROADMAP.md`、`docs/WORKFLOW.md`。
   - 简要说明 Windows 本地开发前置依赖（Flutter SDK + Visual Studio C++ 桌面开发工具）与后续运行方式占位。

## 3. 范围限制
- 只新增 `.gitignore` 和 `README.md`。
- 不要修改 `AGENTS.md`、`docs/` 或 `scripts/` 下的已有文件。
- 本任务阶段本机尚未安装 Flutter，不需要执行 `flutter` 命令。

## 4. 验收标准
- `.gitignore` 和 `README.md` 均存在、编码为 UTF-8、格式整洁无乱码。
- 内容与 `AGENTS.md` 和 `docs/ARCHITECTURE.md` 保持完全一致。
