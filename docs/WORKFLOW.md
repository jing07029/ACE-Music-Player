# AI 协同开发指南（新手友好版）

这是你第一次使用「双 AI 协同」开发项目，这里把工作方式总结成最简单清晰的流程，让你随时掌握全局进度。

## 1. 团队角色
- **你（产品负责人 / 拍板者）**：提需求、看效果、决定颜值和交互细节、批准本地环境安装或运行命令。
- **Antigravity（我：总架构师 & 项目经理）**：
  - 制定总体架构（`docs/ARCHITECTURE.md`）与路线图（`docs/ROADMAP.md`）；
  - 每次把一个清晰、可控的小目标写成书面任务单（`docs/tasks/Txxx-名称.md`）；
  - 通过本地脚本把任务单发给 Codex 执行；
  - 审查 Codex 写的每一行代码（`git diff`），跑测试、帮你排查编译问题，确认没问题后再发下一张任务单。
- **Codex（执行工程师）**：
  - 严格阅读 `AGENTS.md` 和我分配的书面任务单；
  - 在工作区里专注编写代码与单元测试；
  - 输出改动报告交给我验收。

## 2. 一次标准迭代怎么运转？
```text
[我写任务单 docs/tasks/T00x.md]
        ↓
[我调用 scripts/run-codex-task.ps1 派发给本地 Codex]
        ↓
[Codex 在仓库中写代码 & 跑单测]
        ↓
[我审查 git diff、跑 flutter analyze / test、启动 Windows 端验证]
        ↓
[向你汇报成果，你体验后提出意见或进入下一张任务单]
```

## 3. 如果以后连不上 Codex 怎么办？
本机 Codex CLI 位于 VS Code 扩展目录：
`C:\Users\Sun Jing\.vscode\extensions\openai.chatgpt-26.1201.41126-win32-x64\bin\windows-x86_64\codex.exe`

`scripts/run-codex-task.ps1` 会自动按以下顺序查找可用 Codex：
1. 先找系统 `PATH` 中的 `codex`；
2. 若找不到，自动扫描 `%USERPROFILE%\.vscode\extensions\openai.chatgpt-*\bin\windows-x86_64\codex.exe`（即使以后 VS Code 插件升级了版本号也能自动找到！）。

**常见排查**：
- **登录过期**：在 PowerShell 中运行一次 `<codex.exe路径> login` 重新扫码/浏览器登录即可。
- **网络/代理问题**：确认本机能访问 OpenAI 服务（必要时配置 `HTTPS_PROXY`）。
- **如果你想在任意终端直接敲 `codex`**：可以把上述 `windows-x86_64` 目录添加到 Windows 用户环境变量 `PATH` 中。
